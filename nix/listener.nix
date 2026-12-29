{
  stdenv,
  dave,
  libsodium,
  openssl,
  nlohmann_json,
}:
stdenv.mkDerivation {
  name = "discord-listener";
  src = dave.src;
  buildInputs = [
    dave
    dave.mlspp
    libsodium
    openssl
    nlohmann_json
  ];
  buildPhase = ''
    mkdir -p $out
    $CXX -std=c++17 -fPIC -shared -Wl,-z,defs -UNDEBUG \
      -Icpp/src -Icpp/test -I${dave.mlspp}/include/mlspp \
      ${../tests/listener.cpp} cpp/test/external_sender.cpp \
      -ldave -lmlspp -lhpke -ltls_syntax -lbytes -lcrypto -lsodium -o $out/listener.so
  '';
  dontInstall = true;
}
