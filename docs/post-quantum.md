# Post-quantum position

## Summary

Visitors reaching `app.ajwportfolio.uk` through Cloudflare get hybrid post-quantum key exchange (`X25519MLKEM768`). The connection from Cloudflare to Azure, and the app's default Azure address, still use classical `X25519`. Every certificate in the service and the zone's DNSSEC keys use classical signatures (RSA or ECDSA), because public certificate authorities don't issue post-quantum certificates yet.

This is a tested position, not a post-quantum implementation. The post-quantum cryptography comes from Cloudflare and OpenSSL. My part was choosing the settings, testing each connection, and recording what is and isn't covered.

## Why key exchange comes first

Key exchange protects confidentiality. Someone can record encrypted traffic today and decrypt it once a large enough quantum computer exists ("harvest now, decrypt later"). Anything that needs to stay secret for years is exposed now, even though the attack happens later.

Signatures protect authentication. They only matter during the handshake, to prove the server is who it says it is. Breaking one years later gains nothing, because the connection is long over. That is why key exchange is moving to post-quantum algorithms first, and why certificate signatures can follow later.

## What I tested

All tests used OpenSSL 3.5.5 on my PC, which offers `X25519MLKEM768` by default.

| | Azure directly (DNS only) | Through Cloudflare (proxied) |
| --- | --- | --- |
| Certificate | DigiCert (GeoTrust TLS RSA CA G1), RSA 2048 | Let's Encrypt, ECDSA P-384 |
| Key exchange chosen | `X25519` | `X25519MLKEM768` |
| Forcing `-groups X25519MLKEM768` | handshake failure (alert 40) | succeeds |
| TLS 1.2 | accepted | refused (alert 70, protocol version) |

Azure Container Apps' ingress doesn't support ML-KEM, and as far as I know it has no setting for key exchange groups. Proxying through Cloudflare is the only way this service can offer post-quantum key exchange to visitors at the moment.

## Inventory

`scripts/cert-inventory.sh` connects to each TLS endpoint and records the certificate and the key exchange. It reads the Azure address from Terraform output, so the origin address isn't stored in the repo. Output on 18th December 2026:

```
WHERE    ISSUER                 KEY                  SIGNATURE                KEY EXCHANGE     PQ    DAYS  STATUS
visitor  Let's Encrypt          id-ecPublicKey 384   ecdsa-with-SHA384        X25519MLKEM768   yes     88  ok
origin   DigiCert Inc           rsaEncryption 2048   sha256WithRSAEncryption  X25519           no     181  ok
bypass   Microsoft Corporation  rsaEncryption 2048   sha384WithRSAEncryption  X25519           no      98  ok

DNSSEC key algorithm for ajwportfolio.uk: 13 (13 = ECDSA P-256)
```

- **visitor** is the public path: browser to Cloudflare.
- **origin** is Azure's ingress asked for `app.ajwportfolio.uk`, which is what Cloudflare sees on the second leg.
- **bypass** is the app's default Azure address, which skips Cloudflare.

The script flags any certificate with fewer than 30 days left.

| Where | Protects | Renewed by | Quantum position |
| --- | --- | --- | --- |
| Visitor to Cloudflare | key exchange and Cloudflare's certificate | Cloudflare (Universal certificate, plus a backup certificate) | key exchange post-quantum; signature classical |
| Cloudflare to Azure | key exchange and Azure's managed certificate | Azure, only while the CNAME is DNS only | both classical |
| Azure default address | key exchange and Microsoft's wildcard certificate | Microsoft | both classical; skips Cloudflare |
| DNSSEC | signatures on the zone's records | Cloudflare | classical (ECDSA P-256) |

## Decisions

- I proxy the app's CNAME through Cloudflare so visitors get post-quantum key exchange. Azure can only issue and renew its managed certificate while the CNAME is DNS only, so the proxy is a switch (`cname_proxied`) that defaults to off. A rebuild issues the certificate first, then I switch the proxy on.
- Cloudflare's minimum TLS version is 1.3. Hybrid post-quantum key exchange only exists in TLS 1.3, and every current browser supports it.
- The encryption mode is Full (strict), set in Terraform, with Cloudflare's automatic SSL/TLS mode turned off so a scan can't change it.
- I haven't tried to get post-quantum certificates, because no public CA issues them yet.

## What would change later

- If Azure adds ML-KEM to the Container Apps ingress, the origin and bypass rows would change without any code change. Rerunning the inventory would show it.
- In production I would use a Cloudflare Origin CA certificate on the Container App instead of the managed certificate, and restrict ingress to Cloudflare's IP ranges. That removes both the renewal risk and the bypass.
- Post-quantum certificates (ML-DSA signatures) once public CAs issue them and browsers accept them.
- Post-quantum DNSSEC algorithms once they're standardised.
- Public certificate lifetimes drop to 100 days in March 2027 and 47 days in March 2029, so renewal has to stay automatic. The 30-day warning in the script is a first check for that.

## Where this fits

The NCSC's post-quantum migration timeline starts with discovery by 2028: knowing where an organisation uses cryptography and what depends on it. High-priority migration follows from 2028 to 2031, with migration complete by 2035. This repo is the discovery step for one small service, plus the one change that was available now (post-quantum key exchange to visitors).

## Limits

- Results come from my PC's OpenSSL client. A browser that doesn't offer the hybrid group falls back to `X25519`.
- I measured the Cloudflare to Azure leg from my PC, not from Cloudflare's edge. Azure refused ML-KEM outright, so Cloudflare can't negotiate it on that leg either.
- The DS record for DNSSEC was published at `.uk` on 19th December 2026, and `1.1.1.1` returns the `ad` flag.
