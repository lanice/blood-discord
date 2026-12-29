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
      curl = native.curl;
      listener = pkgs.callPackage ./nix/listener.nix { inherit dave; };
      native = pkgs.callPackage ./nix/native.nix { inherit dave; };
      probe =
        soak:
        pkgs.callPackage ./nix/probe.nix {
          inherit
            blood
            native
            listener
            soak
            ;
        };
    in
    {
      packages.x86_64-linux = {
        default = native;
        soak = probe true;
        inherit
          blood
          dave
          curl
          native
          listener
          ;
      };
      checks.x86_64-linux.probe = probe false;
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
