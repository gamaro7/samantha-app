make_identity() {
  local name="$1" bits="$2" days="$3"
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  chmod 700 "$work"
  password=$(openssl rand -hex 24)
  cat > "$work/request.cnf" <<CONF
[req]
distinguished_name = subject
x509_extensions = signing
prompt = no
[subject]
CN = $name
[signing]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONF
  /usr/bin/openssl req -x509 -newkey "rsa:$bits" -nodes -days "$days" -config "$work/request.cnf" \
    -keyout "$work/key.pem" -out "$work/cert.pem" 2>/dev/null
  /usr/bin/openssl pkcs12 -export -name "$name" -inkey "$work/key.pem" -in "$work/cert.pem" \
    -out "$work/identity.p12" -passout "pass:$password"
}
