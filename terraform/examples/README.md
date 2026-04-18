# Examples

Per [terraform-best-practices.com](https://terraform-best-practices.com), examples
are **both documentation and integration test fixtures**.

| Example | Purpose |
|---|---|
| [`minimal/`](./minimal/) | Smallest configuration accepted by the root module — uses defaults |
| [`complete/`](./complete/) | Exercises every module with non-default inputs |

## Validating examples

```bash
cd examples/complete
terraform init
terraform validate            # syntax + schema
terraform plan                # does NOT apply
```

## CI

Both examples are validated in CI via `terraform validate` and `terraform plan`
against a sandboxed AWS account. See [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml).
