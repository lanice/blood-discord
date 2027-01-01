{
  description = "Discord bot voice sender for Blood";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  outputs =
    { self, nixpkgs }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      blood = pkgs.stdenv.mkDerivation {
        pname = "blood";
        version = "0.0.30";
        src = pkgs.fetchurl {
          url = "https://github.com/anomalyco/blood/releases/download/v0.0.30/blood-0.0.30-linux-x86_64.tar.gz";
          hash = "sha256-Y0cJpd89zqC2kirW1IxCbP6SmH8UV8ShPmeKtJFc8as=";
        };
        nativeBuildInputs = [ pkgs.autoPatchelfHook ];
        # The archive has no top directory. Unpacked in the build directory, it would mix
        # with stdenv's env-vars, which refers to the whole build environment.
        dontUnpack = true;
        dontBuild = true;
        dontStrip = true;
        installPhase = ''
          runHook preInstall
          mkdir -p $out/bin $out/lib/blood
          tar -xzf $src -C $out/lib/blood
          ln -s $out/lib/blood/blood $out/bin/blood
          runHook postInstall
        '';
      };
      dave = pkgs.callPackage ./nix/dave.nix { };
      curl = native.curl;
      listener = pkgs.callPackage ./nix/listener.nix { inherit dave; };
      native = pkgs.callPackage ./nix/native.nix { inherit dave; };
      probe = options: pkgs.callPackage ./nix/probe.nix ({ inherit blood native listener; } // options);
    in
    {
      packages.x86_64-linux = {
        default = native;
        soak = probe { soak = true; };
        inherit
          blood
          dave
          curl
          native
          listener
          ;
      };
      checks.x86_64-linux = {
        probe = probe { };
        bindings = probe { sanitize = true; };
      };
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
