# Match the OpenSSL 3 overlay in discord/libdave's cpp/vcpkg-alts.
{
  stdenv,
  fetchurl,
  cmake,
  openssl,
  nlohmann_json,
}:
let
  mlspp = stdenv.mkDerivation {
    pname = "mlspp";
    version = "1cc50a1";
    src = fetchurl {
      name = "mlspp.tar.gz";
      url = "https://codeload.github.com/cisco/mlspp/tar.gz/1cc50a124a3bc4e143a787ec934280dc70c1034d";
      hash = "sha256-ep1jGGJ+VIkDvGXD3FpN5KkCkJg+/qmkmvhWHtP5mfU=";
    };
    nativeBuildInputs = [ cmake ];
    buildInputs = [
      openssl
      nlohmann_json
    ];
    postPatch = ''
      sed -i '/add_subdirectory(mls_ds)/d; /add_subdirectory(mls_vectors)/d' lib/CMakeLists.txt
    '';
    cmakeFlags = [
      "-DMLS_CXX_NAMESPACE=mlspp"
      "-DDISABLE_GREASE=ON"
      "-DCMAKE_POSITION_INDEPENDENT_CODE=ON"
    ];
  };
in
stdenv.mkDerivation {
  pname = "libdave";
  version = "1.3.0";
  src = fetchurl {
    name = "libdave.tar.gz";
    url = "https://codeload.github.com/discord/libdave/tar.gz/refs/tags/v1.3.0/cpp";
    hash = "sha256-LgHsL7Xw9HhSGY0X2klgW4gAvJcSOXBorLswRjBu0j0=";
  };
  postUnpack = "sourceRoot+=/cpp";
  nativeBuildInputs = [ cmake ];
  buildInputs = [
    mlspp
    openssl
    nlohmann_json
  ];
  cmakeFlags = [
    "-DBUILD_SHARED_LIBS=ON"
    # Keep the statically linked MLS implementation private. Interposed
    # C++ globals otherwise get destructed twice in multi-SDK processes.
    "-DCMAKE_SHARED_LINKER_FLAGS=-Wl,--exclude-libs,ALL"
    "-DPERSISTENT_KEYS=OFF"
  ];
  passthru = { inherit mlspp; };
}
