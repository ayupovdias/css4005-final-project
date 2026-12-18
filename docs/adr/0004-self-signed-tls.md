# ADR-0004: HTTPS with a self-signed certificate in ACM

Status: accepted

## Context

The load balancer must serve HTTPS. ACM public certificates are free, but they need a domain that I own for DNS validation. I do not have a domain for this project.

## Decision

Terraform creates an RSA key and a self-signed certificate (`tls` provider) for the ALB DNS name and imports it into ACM. The HTTPS listener uses the `ELBSecurityPolicy-TLS13-1-2-2021-06` policy (TLS 1.2 and 1.3). The HTTP listener only redirects to HTTPS with 301.

## Alternatives considered

- Buy a domain and use an ACM certificate with DNS validation: the correct production setup, but it costs money and time.
- HTTP only: fails the requirement and sends data in clear text.

## Consequences

- Browsers show a warning because no trusted CA signed the certificate. Traffic is still encrypted. Tools need `-k` (curl) or `insecureSkipTLSVerify` (k6).
- With a real domain I would change only the certificate resource to `aws_acm_certificate` with DNS validation and add a Route 53 record. Nothing else changes.
- The private key of the certificate is stored in Terraform state, which lives in a private, encrypted, versioned S3 bucket.
