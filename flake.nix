{
  description = "Discord bot voice sender for Blood";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  outputs =
    { self, nixpkgs }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      blood = pkgs.stdenv.mkDerivation {
        pname = "blood";
        version = "0.0.26";
        src = pkgs.fetchurl {
          url = "https://github.com/anomalyco/blood/releases/download/v0.0.26/blood-0.0.26-linux-x86_64.tar.gz";
          hash = "sha256-SNhVlUCDERKuNdVpnbmQ7sUXZWbu6OOsKVBf005iweY=";
        };
        sourceRoot = ".";
        nativeBuildInputs = [ pkgs.autoPatchelfHook ];
        dontBuild = true;
        dontStrip = true;
        installPhase = ''
          runHook preInstall
          root=$(dirname "$(find . -name std-store -type d)")
          mkdir -p $out/bin $out/lib
          cp -r "$root" $out/lib/blood
          ln -s $out/lib/blood/blood $out/bin/blood
          runHook postInstall
        '';
      };
      dave = pkgs.callPackage ./nix/dave.nix { };
      curl = pkgs.curlMinimal.override { websocketSupport = true; };
      listener = pkgs.callPackage ./nix/listener.nix { inherit dave; };
      native = pkgs.callPackage ./nix/native.nix { inherit dave curl; };
    in
    {
      packages.x86_64-linux = {
        inherit
          blood
          dave
          curl
          native
          listener
          ;
      };
      checks.x86_64-linux.probe =
        pkgs.runCommand "discord-probe"
          {
            nativeBuildInputs = [
              blood
              pkgs.llvmPackages_21.clang
              pkgs.openssl
              (pkgs.python3.withPackages (p: [ p.websockets ]))
            ];
            buildInputs = [ native ];
          }
          ''
            export HOME=$TMPDIR BLOOD_OFFLINE=1 BLOOD_CC=${pkgs.llvmPackages_21.clang}/bin/clang
            export NIX_LDFLAGS="-rpath ${native}/lib $NIX_LDFLAGS"
            mkdir candidate
            cd candidate
            cp -r --no-preserve=mode ${./discord} discord
            cp -r --no-preserve=mode ${./examples} examples
            cp ${./workspace.blood} workspace.blood
            cp ${./package.lock} package.lock
            cp ${./tests/probe.blood} discord/probe_tests.blood
            source ${./tests/certs.sh}
            clang -shared -fPIC ${./tests/redirect.c} -ldl -o redirect.so
            export PYTHONPATH=${./tests} RECEIVER=${listener}/listener.so
            python3 ${./tests/probe.py}
            cp ${./tests/flow.blood} discord/flow_tests.blood
            blood build example.send.main --release -o sender
            OPUS_LIBRARY=${pkgs.libopus}/lib/libopus.so.0 python3 examples/diagnostic.py >frames.bin
            for mode in --test --example; do
              result=0
              timeout 60 python3 ${./tests/flow.py} "$mode" >flow.log 2>&1 || result=$?
              if grep -q canary flow.log; then echo "Credential exposure"; exit 1; fi
              cat flow.log
              test "$result" = 0
            done
            touch $out
          '';
      devShells.x86_64-linux.default = pkgs.mkShell {
        packages = [
          blood
          pkgs.llvmPackages_21.clang
          pkgs.gitMinimal
          pkgs.python3
          pkgs.ruff
          pkgs.nixfmt
        ];
        buildInputs = [
          pkgs.libopus
          native
        ];
        OPUS_LIBRARY = "${pkgs.libopus}/lib/libopus.so.0";
        shellHook = ''export NIX_LDFLAGS="-rpath ${
          pkgs.lib.makeLibraryPath [
            pkgs.libopus
            native
          ]
        } $NIX_LDFLAGS"'';
        BLOOD_TOOLCHAIN = "local";
        BLOOD_CC = "${pkgs.llvmPackages_21.clang}/bin/clang";
      };
    };
}
