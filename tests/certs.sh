for name in trusted wrong unknown; do
  san=IP:127.0.0.1,DNS:discord.com,DNS:gateway.discord.gg,DNS:voice.discord.media
  if [ "$name" = wrong ]; then san=DNS:unrelated.invalid; fi
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc -days 1 \
    -keyout "$name.key" -out "$name.pem" -subj "/CN=$name.invalid" \
    -addext subjectAltName="$san" >/dev/null 2>&1
done
cat trusted.pem wrong.pem >bundle.pem
export SSL_CERT_FILE=$PWD/bundle.pem NIX_SSL_CERT_FILE=$PWD/bundle.pem
