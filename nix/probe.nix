{
  runCommand,
  stdenv,
  writeShellScript,
  lib,
  blood,
  llvmPackages_21,
  python3,
  openssl,
  libopus,
  native,
  listener,
  soak ? false,
  sanitize ? false,
}:
let
  binding =
    if sanitize then
      native.overrideAttrs {
        pname = "discord-io-instrumented";
        NIX_CFLAGS_COMPILE = "-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer";
        dontStrip = true;
      }
    else
      native;
  # Load ASan before the test socket shim. Some test subprocesses have
  # an empty environment, so link the runtime first in executables too.
  # Keep both preloads out of Clang and its linker.
  asan = "${stdenv.cc.cc.lib}/lib/libasan.so";
  clang = "${llvmPackages_21.clang}/bin/clang";
  instrumented = writeShellScript "clang" ''
    unset LD_PRELOAD
    export NIX_LDFLAGS_BEFORE="--no-as-needed ${asan}"
    exec ${clang} "$@"
  '';
  rotate = if soak then 7500 else 100;
  packets = if soak then 15000 else 205;
in
runCommand
  (
    if soak then
      "discord-soak"
    else if sanitize then
      "discord-bindings"
    else
      "discord-probe"
  )
  {
    nativeBuildInputs = [
      blood
      llvmPackages_21.clang
      openssl
      (python3.withPackages (p: [ p.websockets ]))
    ];
    buildInputs = [ binding ];
    BLOOD_CC = if sanitize then instrumented else clang;
    TEST_PRELOAD = lib.optionalString sanitize "${asan}:";
  }
  ''
    export HOME=$TMPDIR BLOOD_OFFLINE=1 BLOOD_NO_VERDICT_CACHE=1
    export NIX_LDFLAGS="-rpath ${binding}/lib $NIX_LDFLAGS"
    mkdir candidate
    cd candidate
    cp -r --no-preserve=mode ${../discord} discord
    cp -r --no-preserve=mode ${../examples} examples
    cp ${../workspace.blood} workspace.blood
    cp ${../package.lock} package.lock
    source ${../tests/certs.sh}
    clang -shared -fPIC ${../tests/redirect.c} -ldl -o redirect.so
    export PYTHONPATH=${../tests} RECEIVER=${listener}/listener.so
    ${lib.optionalString (!soak) ''
      cp ${../tests/probe.blood} discord/probe_tests.blood
      python3 ${../tests/probe.py}
      blood build example.send.main --release -o sender
      OPUS_LIBRARY=${libopus}/lib/libopus.so.0 python3 examples/diagnostic.py >frames.bin
    ''}
    export ROTATE=${toString rotate} PACKETS=${toString packets}
    cat ${../tests/flow.blood} >discord/flow_tests.blood
    echo "priv const ROTATE: u64 = $ROTATE" >>discord/flow_tests.blood
    echo "priv const PACKETS: u64 = $PACKETS" >>discord/flow_tests.blood
    for mode in --test ${lib.optionalString (!soak) "--example"}; do
      result=0
      timeout ${if soak then "360" else "60"} python3 ${../tests/flow.py} "$mode" >flow.log 2>&1 || result=$?
      if grep -q canary flow.log; then echo "Credential exposure"; exit 1; fi
      cat flow.log
      test "$result" = 0
    done
    touch $out
  ''
