{
  stdenv,
  dave,
  curlMinimal,
  nlohmann_json,
  openssl,
  libsodium,
  libopus,
  zlib,
}:
let
  curl = curlMinimal.override {
    websocketSupport = true;
    opensslSupport = true;
    http2Support = false;
    gssSupport = false;
    scpSupport = false;
  };
in
stdenv.mkDerivation {
  passthru = { inherit curl; };
  pname = "discord-io";
  version = "0.2.0";
  src = ../native;
  buildInputs = [
    dave
    curl
    libsodium
    libopus
    zlib
  ];
  buildPhase = ''
    flags=(-Wall -Wextra -Werror -fPIC -O2)
    $CC "''${flags[@]}" -std=gnu11 -c network.c
    $CXX "''${flags[@]}" -std=c++17 -shared -Wl,-z,defs media.cpp network.o -ldave -lcurl -lz -lsodium -lopus -o libdiscord_io.so
  '';
  installPhase = ''
    install -Dm755 libdiscord_io.so $out/lib/libdiscord_io.so
    notices=$out/share/licenses/discord-io
    mkdir -p "$notices"
    cd "$notices"
    cp ${../LICENSE} blood-discord.txt
    cp ${dave}/licenses/libdave libdave.txt
    cp ${../licenses/WebRTC.txt} webrtc.txt
    tar xOf ${dave.mlspp.src} --wildcards --no-wildcards-match-slash '*/LICENSE' >mlspp.txt
    cp ${nlohmann_json.src}/LICENSE.MIT nlohmann-json.txt
    grep '^- The class contains ' ${nlohmann_json.src}/README.md >nlohmann-json-components.txt
    cp ${libsodium.src}/LICENSE libsodium.txt
    tar xOf ${libopus.src} opus-${libopus.version}/COPYING >opus.txt
    tar xOf ${curl.src} curl-${curl.version}/COPYING >curl.txt
    tar xOf ${zlib.src} zlib-${zlib.version}/LICENSE >zlib.txt
    tar xOf ${openssl.src} openssl-${openssl.version}/LICENSE.txt >openssl.txt
    for f in *.txt; do test -s "$f"; done
  '';
}
