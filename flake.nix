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
    in
    {
      packages.x86_64-linux = { inherit blood dave curl; };
      devShells.x86_64-linux.default = pkgs.mkShell {
        packages = [
          blood
          pkgs.llvmPackages_21.clang
          pkgs.gitMinimal
          pkgs.nixfmt
        ];
        buildInputs = [ pkgs.libopus ];
        shellHook = ''export NIX_LDFLAGS="-rpath ${
          pkgs.lib.makeLibraryPath [ pkgs.libopus ]
        } $NIX_LDFLAGS"'';
        BLOOD_TOOLCHAIN = "local";
        BLOOD_CC = "${pkgs.llvmPackages_21.clang}/bin/clang";
      };
    };
}
