#!/bin/sh
# Makes the certificate that bundle.sh signs with, once per Mac, in the login keychain. It is not
# trusted for anything; the screen recording permission is tied to it. A new one means that the
# permission has to be given again.
set -e
NAME="Evenly Signing"
if security find-certificate -c "$NAME" >/dev/null 2>&1; then
    echo "\"$NAME\" is already in the keychain."
    exit 0
fi
umask 077
DIR=$(mktemp -d)
trap 'rm -rf "$DIR"' EXIT
cat > "$DIR/settings" <<SETTINGS
[req]
distinguished_name = name
x509_extensions = signing
prompt = no
[name]
CN = $NAME
[signing]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
SETTINGS
/usr/bin/openssl req -x509 -newkey rsa:2048 -sha256 -nodes -days 3650 -config "$DIR/settings" \
    -keyout "$DIR/key.pem" -out "$DIR/certificate.pem" 2>/dev/null
PASSWORD=$(/usr/bin/openssl rand -hex 16)
export PASSWORD
/usr/bin/openssl pkcs12 -export -name "$NAME" -inkey "$DIR/key.pem" -in "$DIR/certificate.pem" \
    -out "$DIR/identity.p12" -passout env:PASSWORD
# -x: the key cannot be taken out of the keychain again. -T: only codesign may ask to use it.
security import "$DIR/identity.p12" -k "$(security login-keychain | tr -d ' "')" -P "$PASSWORD" \
    -x -T /usr/bin/codesign
