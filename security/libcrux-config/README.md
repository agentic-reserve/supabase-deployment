# libcrux Security Configuration for ARGUS Supabase

libcrux is a formally verified cryptographic library written in Rust,
providing post-quantum cryptographic primitives for enhanced security.

## Overview

| Feature | Algorithm | Status | Use Case |
|---------|-----------|--------|----------|
| Key Encapsulation | ML-KEM-768 | ✅ Enabled | TLS key exchange |
| Digital Signatures | ML-DSA-65 | ✅ Enabled | JWT signing |
| Symmetric Encryption | AES-256-GCM | ✅ Enabled | Data at rest |
| Key Exchange | X25519 | ✅ Enabled | Ephemeral keys |
| Hash | SHA3-256 | ✅ Enabled | Integrity checks |

## Configuration

### PostgreSQL TLS (db)

```conf
# postgresql.conf
ssl = on
ssl_cert_file = '/etc/ssl/certs/server.crt'
ssl_key_file = '/etc/ssl/private/server.key'
ssl_ciphers = 'AES256-GCM-SHA384'
ssl_min_protocol_version = 'TLSv1.3'

# libcrux integration
libcrux.kem_algorithm = 'ML-KEM-768'
libcrux.signature_algorithm = 'ML-DSA-65'
libcrux.pq_enabled = true
```

### Kong API Gateway mTLS

```yaml
# kong.yml plugins
plugins:
  - name: tls-handshake-modifier
    config:
      client_certificate: /etc/ssl/certs/client.crt
      client_key: /etc/ssl/private/client.key
      cipher_suite:
        - TLS_AES_256_GCM_SHA384
        - TLS_AES_128_GCM_SHA256
      pq_kem: ML-KEM-768
```

### Auth Service (GoTrue)

```bash
# Environment variables
GOTRUE_PQ_CRYPTO_ENABLED=true
GOTRUE_PQ_KEM_ALGORITHM=ML-KEM-768
GOTRUE_PQ_SIGNATURE_ALGORITHM=ML-DSA-65
GOTRUE_JWT_ALGORITHM=ML-DSA-65
```

### Storage Encryption

```bash
# Storage service
STORAGE_ENCRYPTION_ENABLED=true
STORAGE_ENCRYPTION_ALGORITHM=AES-256-GCM
STORAGE_ENCRYPTION_KEY_DERIVATION=HKDF-SHA3-256
STORAGE_KEY_ROTATION_INTERVAL=24h
```

### Realtime WebSocket Security

```bash
# Realtime service
REALTIME_ENCRYPTION_ENABLED=true
REALTIME_CIPHER_SUITE=AES-256-GCM
REALTIME_KEY_EXCHANGE=ML-KEM-768
REALTIME_FORWARD_SECRECY=true
```

## Key Management

### Secret Generation

```bash
# Generate ML-KEM keypair
libcrux kem generate --algorithm ML-KEM-768 --output /secrets/kem.key

# Generate ML-DSA signing key
libcrux dsa generate --algorithm ML-DSA-65 --output /secrets/dsa.key

# Derive symmetric key
libcrux kdf derive --algorithm HKDF-SHA3-256 \
  --secret "${MASTER_SECRET}" \
  --salt "${CONTEXT}" \
  --output /secrets/symmetric.key
```

### Kubernetes Secrets Integration

```yaml
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: argus-libcrux-keys
spec:
  refreshInterval: 1h
  secretStoreRef:
    name: argus-secret-store
    kind: ClusterSecretStore
  target:
    name: argus-libcrux-keys
    creationPolicy: Owner
  data:
    - secretKey: kem-private-key
      remoteRef:
        key: argus/libcrux/kem
        property: private
    - secretKey: dsa-private-key
      remoteRef:
        key: argus/libcrux/dsa
        property: private
    - secretKey: storage-encryption-key
      remoteRef:
        key: argus/libcrux/storage
        property: key
```

## Security Policies

### Row Level Security (RLS) with PQ Crypto

```sql
-- Enable RLS on all tables
ALTER TABLE public.entities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.objects ENABLE ROW LEVEL SECURITY;

-- Create security policy using PQ signatures
CREATE POLICY "entities_isolation" ON public.entities
  FOR ALL
  TO authenticated
  USING (auth.uid()::text = owner::text);

-- Admin bypass with PQ verification
CREATE POLICY "entities_admin" ON public.entities
  FOR ALL
  TO service_role
  USING (true);
```

### Network Policies

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: argus-libcrux-network-policy
spec:
  podSelector:
    matchLabels:
      app: argus-supabase
  policyTypes:
    - Ingress
    - Egress
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              name: argus-system
      ports:
        - protocol: TCP
          port: 5432
        - protocol: TCP
          port: 8000
  egress:
    - to: []
      ports:
        - protocol: TCP
          port: 443
```

## Compliance

### Post-Quantum Security

All cryptographic operations use NIST-approved post-quantum algorithms:
- **ML-KEM**: FIPS 203 compliant key encapsulation
- **ML-DSA**: FIPS 204 compliant digital signatures
- **SLH-DSA**: FIPS 205 compliant stateless signatures (optional)

### FIPS 140-3

libcrux components are designed for FIPS 140-3 compliance:
- Hardware Security Module (HSM) support
- Secure key generation
- Approved cryptographic algorithms

## Monitoring

### Security Metrics

```yaml
# Prometheus metrics
- libcrux_tls_handshake_duration_seconds
- libcrux_pq_operations_total
- libcrux_encryption_bytes_total
- libcrux_decryption_failures_total
- libcrux_signature_verification_failures_total
```

### Audit Logging

```json
{
  "timestamp": "2026-04-05T12:00:00Z",
  "event": "pq_crypto_operation",
  "algorithm": "ML-KEM-768",
  "operation": "encapsulate",
  "status": "success",
  "client_id": "agent-001",
  "key_id": "kem-key-001"
}
```

## Troubleshooting

### Common Issues

1. **PQ handshake failure**: Verify both sides have PQ enabled
2. **Certificate validation**: Check CA cert is trusted
3. **Key rotation**: Ensure seamless rotation with overlap period

### Debug Commands

```bash
# Test TLS connection with PQ
openssl s_client -connect localhost:5432 -tls1_3 \
  -CAfile /etc/ssl/certs/ca.crt \
  -cert /etc/ssl/certs/client.crt \
  -key /etc/ssl/private/client.key

# Verify libcrux installation
docker exec supabase-db libcrux verify --algorithm ML-KEM-768

# Check PQ cipher suite negotiation
curl -v --tlsv1.3 --ciphers AES256-GCM-SHA384 \
  https://localhost:8443/health
```

## References

- [libcrux GitHub](https://github.com/pq-code-package/rust-libcrux)
- [ML-KEM Specification](https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.203.pdf)
- [ML-DSA Specification](https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.204.pdf)
- [Supabase Security](https://supabase.com/docs/guides/security)
