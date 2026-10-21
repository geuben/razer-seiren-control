#!/bin/zsh
# Installs SeirenMute for the current user: signs it with a local identity
# (created on first install), copies it to ~/Applications and starts it at
# login. Re-run to update; permissions survive because the signing identity
# stays the same.
set -euo pipefail
here=${0:A:h}

identity="SeirenMute Local Signing"
label=local.seiren-mute
app_src="$here/SeirenMute.app"
app_dst="$HOME/Applications/SeirenMute.app"
agent="$HOME/Library/LaunchAgents/$label.plist"
log_file="$HOME/Library/Logs/SeirenMute.log"
keychain="$HOME/Library/Keychains/login.keychain-db"

[[ -d $app_src ]] || { echo "SeirenMute.app not found next to install.sh" >&2; exit 1; }

# 1. A self-signed code-signing identity. macOS ties Accessibility and
#    Automation permissions to it, so updates signed with it keep them.
if ! security find-identity -v -p codesigning | grep -q "\"$identity\""; then
    echo "Creating signing identity \"$identity\" (one-time)…"
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    cat > "$tmp/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $identity
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF
    /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$tmp/cert.cnf" \
        -keyout "$tmp/key.pem" -out "$tmp/cert.pem" 2>/dev/null
    pass=$(/usr/bin/openssl rand -hex 16)
    /usr/bin/openssl pkcs12 -export -inkey "$tmp/key.pem" -in "$tmp/cert.pem" \
        -name "$identity" -out "$tmp/id.p12" -passout "pass:$pass"
    security import "$tmp/id.p12" -k "$keychain" -P "$pass" -T /usr/bin/codesign >/dev/null
    echo "macOS will ask for your login password to trust this certificate for code signing."
    security add-trusted-cert -p codeSign -k "$keychain" "$tmp/cert.pem"
fi

# 2. Install the signed app.
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
mkdir -p "$HOME/Applications"
rm -rf "$app_dst"
ditto "$app_src" "$app_dst"
xattr -dr com.apple.quarantine "$app_dst" 2>/dev/null || true
codesign --force -s "$identity" -i "$label" "$app_dst"

# 3. Start at login, restart if it exits.
mkdir -p "${agent:h}" "${log_file:h}"
cat > "$agent" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key><string>$label</string>
	<key>ProgramArguments</key>
	<array>
		<string>$app_dst/Contents/MacOS/seiren-mute</string>
		<string>run</string>
	</array>
	<key>RunAtLoad</key><true/>
	<key>KeepAlive</key><true/>
	<key>ProcessType</key><string>Interactive</string>
	<key>StandardOutPath</key><string>$log_file</string>
	<key>StandardErrorPath</key><string>$log_file</string>
</dict>
</plist>
EOF
launchctl bootstrap "gui/$(id -u)" "$agent"

cat <<EOF

Installed and running. Log: $log_file

Next (one-time):
  1. Accessibility (for Teams): approve the prompt, or add
     $app_dst in System Settings → Privacy & Security → Accessibility.
  2. Chrome (for Meet): View → Developer → Allow JavaScript from Apple Events.
     With Chrome open, macOS asks once whether SeirenMute may control Chrome — allow it.
  3. Check: $here/seirenctl check
EOF
