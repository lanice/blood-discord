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
  version = "0.2.1";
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
    # nixpkgs may fetch a source as an archive or as a directory.
    show() {
      if [ -d "$1" ]; then
        cat "$1/$2"
      else
        tar xOf "$1" --wildcards --no-wildcards-match-slash "*/$2"
      fi
    }
    show ${dave.mlspp.src} LICENSE >mlspp.txt
    show ${nlohmann_json.src} LICENSE.MIT >nlohmann-json.txt
    show ${nlohmann_json.src} README.md | grep '^- The class contains ' >nlohmann-json-components.txt
    show ${libsodium.src} LICENSE >libsodium.txt
    show ${libopus.src} COPYING >opus.txt
    show ${curl.src} COPYING >curl.txt
    show ${zlib.src} LICENSE >zlib.txt
    show ${openssl.src} LICENSE.txt >openssl.txt
    for f in *.txt; do test -s "$f"; done
  '';
}
