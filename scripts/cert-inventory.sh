#!/usr/bin/env bash
# Crypto inventory for this service: the certificate and key exchange at each TLS endpoint, for post-quantum planning and expiry checks.
# Run from the repo root after az login. It reads the app's Azure address from Terraform, so the origin isn't written into the repo.
set -u

WARN_DAYS=30
APP="app.ajwportfolio.uk"
ORIGIN=$(terraform -chdir=infra output -raw app_default_fqdn)

# label | host to connect to | name to ask for (SNI)
ENDPOINTS=(
  "visitor|$APP|$APP"
  "origin|$ORIGIN|$APP"
  "bypass|$ORIGIN|$ORIGIN"
)

FORMAT="%-8s %-22s %-20s %-24s %-16s %-4s %5s  %s\n"
printf "$FORMAT" "WHERE" "ISSUER" "KEY" "SIGNATURE" "KEY EXCHANGE" "PQ" "DAYS" "STATUS"

for entry in "${ENDPOINTS[@]}"; do
  IFS='|' read -r label host sni <<< "$entry"

  # One handshake per endpoint, so every field comes from the same connection.
  handshake=$(echo | openssl s_client -connect "$host:443" -servername "$sni" 2>&1)

  cert=$(echo "$handshake" | openssl x509 2>/dev/null)
  if [ -z "$cert" ]; then
    printf "%-8s no certificate returned from %s\n" "$label" "$host"
    continue
  fi

  issuer=$(echo "$cert" | openssl x509 -noout -issuer | sed -n 's/.*O *= *\([^,]*\).*/\1/p')
  text=$(echo "$cert" | openssl x509 -noout -text)
  key_alg=$(echo "$text" | grep -m1 'Public Key Algorithm' | awk -F': ' '{print $2}')
  key_bits=$(echo "$text" | grep -m1 -oE 'Public-Key: \([0-9]+ bit' | grep -oE '[0-9]+')
  sig=$(echo "$text" | grep -m1 'Signature Algorithm' | awk -F': ' '{print $2}')

  # Azure and Cloudflare connections label the key exchange line differently.
  kex=$(echo "$handshake" | grep -m1 -oE '(Peer Temp Key|Negotiated TLS1.3 group): [A-Za-z0-9]+' | awk -F': ' '{print $2}')
  pq=$([[ "$kex" == *MLKEM* ]] && echo yes || echo no)

  end=$(echo "$cert" | openssl x509 -noout -enddate | cut -d= -f2)
  days=$(( ( $(date -d "$end" +%s) - $(date +%s) ) / 86400 ))
  status=$([ "$days" -lt "$WARN_DAYS" ] && echo "RENEW SOON" || echo "ok")

  printf "$FORMAT" "$label" "$issuer" "$key_alg $key_bits" "$sig" "${kex:-unknown}" "$pq" "$days" "$status"
done

echo
echo "DNSSEC key algorithm for ajwportfolio.uk: $(dig +short DNSKEY ajwportfolio.uk @1.1.1.1 | awk '{print $3}' | sort -u | tr '\n' ' ')(13 = ECDSA P-256)"