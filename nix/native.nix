{
  stdenv,
  dave,
  curl,
  libsodium,
  libopus,
  zlib,
}:
stdenv.mkDerivation {
  pname = "discord-io";
  version = "0.1.0";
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
  installPhase = "install -Dm755 libdiscord_io.so $out/lib/libdiscord_io.so";
}
