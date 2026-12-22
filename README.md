# terraform-aws-cognito-custom-message-sender

Terraform module to deploy Lambda functions for the Amazon Cognito
[custom email](https://docs.aws.amazon.com/cognito/latest/developerguide/user-pool-lambda-custom-email-sender.html)
and [custom SMS](https://docs.aws.amazon.com/cognito/latest/developerguide/user-pool-lambda-custom-sms-sender.html)
sender triggers, where a
[Rego](https://www.openpolicyagent.org/docs/policy-language) policy you write
decides whether and how each message is sent.

## Features

- Decide per message whether to send, and with which template and sender
- Send email through Amazon SES or SendGrid, with failover between them
- Send SMS through Amazon SNS
- Rate limits per address, user and message class against SMS pumping
- Optionally verify email addresses before anything is sent
- Retries tuned for short-lived codes, with an optional failure destination

## Usage

```hcl
module "cognito_message_sender" {
  source = "github.com/cruxstack/terraform-aws-cognito-custom-message-sender?ref=v4.x.x"

  email_sender_enabled        = true
  email_sender_policy_content = file("${path.module}/email-policy.rego")

  sms_sender_enabled        = true
  sms_sender_policy_content = file("${path.module}/sms-policy.rego")
}

module "user_pool" {
  source = "github.com/cruxstack/terraform-aws-cognito-userpool?ref=v1.x.x"

  lambda_config = {
    kms_key_id          = module.cognito_message_sender.kms_key_arn
    custom_email_sender = { lambda_arn = module.cognito_message_sender.email_lambda_fn_arn }
    custom_sms_sender   = { lambda_arn = module.cognito_message_sender.sms_lambda_fn_arn }
  }
}
```

The machine running Terraform needs a BuildKit endpoint, such as Docker Desktop,
OrbStack or `BUILDKIT_HOST`, and network access to GitHub. Both
Lambdas run
[cognito-custom-message-sender-go](https://github.com/cruxstack/cognito-custom-message-sender-go),
built from source at `sender_version`.

A minimal email policy:

```rego
package cognito_custom_sender_email_policy

import rego.v1

result := {
    "action": "allow",
    "allow": {
        "srcAddress": "ACME <no-reply@example.com>",
        "providers": {"ses": {"templateId": "acme-code", "templateData": {"appName": "ACME"}}},
    },
}
```

The decrypted code is added to the template data as `code`. The sender's docs
cover the
[policy input and result](https://github.com/cruxstack/cognito-custom-message-sender-go/blob/main/docs/policies.md)
and have
[example policies](https://github.com/cruxstack/cognito-custom-message-sender-go/tree/main/examples/policies).
See [`examples/complete`](examples/complete) for a full setup.

## Inputs

This module also accepts the [`cloudposse/label/null`](https://registry.terraform.io/modules/cloudposse/label/null/latest) context inputs, such as `name`, `tags` and `context`.

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `email_sender_enabled` | Whether or not the email sender is enabled. | `bool` | `false` | no |
| `email_sender_policy_content` | The content of the Rego policy for the email sender. It must declare 'package cognito_custom_sender_email_policy'. | `string` | `""` | no |
| `email_sender_providers` | Email providers to send with, in order: 'ses' and 'sendgrid'. With more than one, an email that the first provider can't send is sent with the next. | `list(string)` | `["ses"]` | no |
| `email_verification_enabled` | Verify the address before the policy runs and pass the result as input.emailVerification. | `bool` | `true` | no |
| `email_verification_provider` | Email verification provider: 'offline' (syntax check) or 'sendgrid' (SendGrid Email Address Validation). | `string` | `"offline"` | no |
| `email_verification_allowlist` | Email domains that are treated as valid without verification. | `list(string)` | `[]` | no |
| `email_sender_rate_limit` | Email rate limiting per destination address, per user, and per message class. Disabled by default. See the README for each field. | `object` | `{}` | no |
| `email_sender_event_invoke_config` | Asynchronous invocation settings for the email sender Lambda. Cognito invokes custom sender triggers asynchronously and its codes expire within minutes, so the default keeps events for 5 minutes and retries once. Set to null to use the AWS defaults (2 retries, events kept for up to 6 hours). | `object` | `{}` | no |
| `sendgrid_api_host` | SendGrid API host for sending and verification. Accounts with EU data residency use `https://api.eu.sendgrid.com`. | `string` | `"https://api.sendgrid.com"` | no |
| `sendgrid_email_send_api_key` | SendGrid API key with Mail Send access. Required when 'sendgrid' is in email_sender_providers. | `string` | `""` | no |
| `sendgrid_email_verification_api_key` | SendGrid API key with Email Address Validation access. Required when email_verification_provider is 'sendgrid'. | `string` | `""` | no |
| `sms_sender_enabled` | Whether or not the SMS sender is enabled. | `bool` | `false` | no |
| `sms_sender_policy_content` | The content of the Rego policy for the SMS sender. It must declare 'package cognito_custom_sender_sms_policy'. Rego v0 policies written for the earlier Node.js sender are accepted. | `string` | `""` | no |
| `sms_sender_rate_limit` | SMS rate limiting per phone number, per user, and per message class. Disabled by default. See the README for each field. | `object` | `{}` | no |
| `sms_sender_history_enabled` | Record each SMS in a DynamoDB history table and pass recent attempts to the policy as input.history.recentAttempts. | `bool` | `true` | no |
| `sms_sender_throttle_period_in_minutes` | The window, in minutes, that input.history.recentAttempts counts over. It must be a positive integer. | `number` | `15` | no |
| `sms_sender_event_invoke_config` | Asynchronous invocation settings for the SMS sender Lambda. The default keeps events for 5 minutes and retries once. Set to null to use the AWS defaults (2 retries, events kept for up to 6 hours). | `object` | `{}` | no |
| `sender_version` | Git tag of cruxstack/cognito-custom-message-sender-go to build for both sender Lambdas. 'latest' builds its default branch, which can include breaking changes. | `string` | `"v3.0.0"` | no |
| `lambda_architecture` | Instruction set of the sender Lambdas: 'arm64' (Graviton, lower cost) or 'x86_64'. | `string` | `"arm64"` | no |
| `service_log_level` | The log level of the sender Lambdas: 'debug', 'info', 'warn', or 'error'. 'debug' logs every event, including user attributes. | `string` | `"info"` | no |

See the [registry](https://registry.terraform.io/modules/cruxstack/cognito-custom-message-sender/aws/latest?tab=inputs)
for every input.

## Outputs

| Name | Description |
| --- | --- |
| `email_lambda_fn_arn` | ARN of the email sender Lambda (empty when disabled). Set it as the user pool's custom email sender. |
| `kms_key_arn` | ARN of the KMS key Cognito encrypts codes with. Set it as the user pool's lambda_config.kms_key_id. |
| `rate_limit_table_arn` | ARN of the DynamoDB table shared by email and SMS rate limiting (empty when both are disabled). |
| `sms_history_table_arn` | ARN of the SMS history table (empty when the SMS history is disabled). |
| `sms_lambda_fn_arn` | ARN of the SMS sender Lambda (empty when disabled). Set it as the user pool's custom SMS sender. |

## Provider failover

AWS can pause SES sending for an account at any time. With more than one
provider in `email_sender_providers`, each email is sent with the first
provider that succeeds. SES moves to the end of the list while its account
reports sending paused. If every provider fails, the Lambda returns an error
so the event is retried and, with a failure destination, kept.

```hcl
email_sender_providers      = ["ses", "sendgrid"]
sendgrid_email_send_api_key = var.sendgrid_email_send_api_key
```

The policy must return a template for each provider that should be able to
send:

```rego
result := {
    "action": "allow",
    "allow": {
        "srcAddress": "ACME <no-reply@example.com>",
        "providers": {
            "ses": {"templateId": "acme-code", "templateData": {}},
            "sendgrid": {"templateId": "d-0123456789abcdef", "templateData": {}},
        },
    },
}
```

SendGrid keys are stored as Lambda environment variables, which anyone who
can read the function's configuration can see.

## Rate limiting

Rate limiting caps how many emails or SMS one destination, one user, or one
message class can receive in a time window. Anyone with a public app client
ID can make Cognito send codes, for example with passwordless sign-in, and
Cognito's own caps are per requester IP. Every SMS costs money, and SMS
pumping targets exactly these flows.

```hcl
email_sender_rate_limit = { enabled = true }
sms_sender_rate_limit   = { enabled = true }
```

With only `enabled = true`, these limits apply per destination:

| Class | Cognito triggers | Email | SMS |
| --- | --- | --- | --- |
| `authentication` | `Authentication` | 5 per 15m, 20 per 24h | 5 per 15m, 10 per 24h |
| `signup` | `SignUp`, `ResendCode` | 3 per 1h, 10 per 24h | 3 per 1h, 5 per 24h |
| `forgot_password` | `ForgotPassword` | 5 per 1h | 3 per 1h, 5 per 24h |
| `attribute` | `UpdateUserAttribute`, `VerifyUserAttribute` | 5 per 1h | 3 per 1h |
| `notification` | `AccountTakeOverNotification` (email only) | 3 per 1h | n/a |
| `admin` | `AdminCreateUser` | exempt | exempt |

Every field is optional. Omitted fields keep their defaults, including fields
inside a class:

| Field | Description | Default |
| --- | --- | --- |
| `enabled` | Turn rate limiting on. | `false` |
| `fail_mode` | `open` sends when DynamoDB fails; `closed` drops the message. | `"open"` |
| `timeout` | Deadline for all rate limit calls per message (`ms` or `s`, at most `10s`). | `"1s"` |
| `dedupe_ttl` | How long retry markers are kept (`m` or `h`). | `"6h"` |
| `metric_namespace` | CloudWatch namespace for metrics. | `"CognitoCustomMessageSender"` |
| `user_key` | Key for per-user limits: `sub` or `userName`. | `"sub"` |
| `normalize` | Email only: `strip_plus_tag` and `strip_gmail_dots` address normalization. | both `true` |
| `exempt` | `classes` that are never counted; for email also `domains`. | `classes = ["admin"]` |
| `global` | `mode` (`count` or `enforce`), `shards` (1-100), `degrade_fraction` (0-1]. | `count`, `4`, `0.8` |
| `classes.<class>` | `destination`, `user`, and `global` lists of `{ window, max }`, plus `global_mode`. | see table above |

A window is a positive integer followed by `s`, `m`, `h`, or `d` (for example
`15m` or `24h`), and `max` is a positive integer.

```hcl
sms_sender_rate_limit = {
  enabled = true
  global  = { mode = "enforce" }
  classes = {
    authentication = {
      destination = [{ window = "15m", max = 3 }, { window = "24h", max = 10 }]
      global      = [{ window = "1h", max = 2000 }]
    }
  }
}
```

Global limits count every message in a class and have no defaults, because
they depend on normal traffic. They are the main defense against SMS pumping,
which spreads across many numbers. In `count` mode they only log and emit a
metric; set a max above the observed peak before you switch to `enforce`.

When either channel has rate limiting on, the module creates one DynamoDB
table (`PAY_PER_REQUEST`, string hash key `pk`, TTL on `ttl`) and grants the
Lambdas `dynamodb:BatchGetItem`, `dynamodb:PutItem` and `dynamodb:UpdateItem`
on it. Things to know:

- A throttled recipient gets no message, but the Cognito API call still
  succeeds, because Cognito invokes the senders asynchronously.
- Lambda retries of the same event are counted once.
- The senders emit CloudWatch Embedded Metric Format metrics
  (`EmailRateLimitDecision`, `SMSRateLimitDecision`, and the matching
  `...GlobalExceeded`) with `class` and `decision` dimensions. No metric or
  table item contains an address or phone number.

See the sender's
[rate limiting docs](https://github.com/cruxstack/cognito-custom-message-sender-go/blob/main/docs/rate-limiting.md)
for decisions, the policy input and trade-offs.

## Asynchronous invocation

Cognito invokes custom sender triggers asynchronously, so Lambda retries
failed invocations. AWS retries twice and keeps events for up to 6 hours by
default, but Cognito codes expire within minutes. Both senders default to
keeping events for 5 minutes and retrying once.

```hcl
email_sender_event_invoke_config = {
  maximum_event_age_in_seconds = 300 # 60-21600
  maximum_retry_attempts       = 1   # 0-2
  on_failure_destination_arn   = "arn:aws:sqs:us-east-1:123456789012:example-dlq"
}
```

`on_failure_destination_arn` sends events that run out of retries or expire to
an SQS queue, SNS topic, S3 bucket, Lambda function or EventBridge event bus.
The module grants the execution role permission to deliver to it. Set the
input to `null` to use the AWS defaults.

## Upgrading

### v3 to v4

v4 runs v3 of the Go sender for both Lambdas. The SMS Lambda moves from the
Node.js sender to the Go sender in place: the function, its name, its log
group and its history table are kept, so the user pool needs no changes.

| v3 | v4 |
| --- | --- |
| `email_sender_version` | `sender_version` (now a pinned tag, not `"latest"`) |
| `email_sender_force_rebuild_id`, `sms_sender_force_rebuild_id` | `sender_force_rebuild_id` |
| `email_failover_enabled`, `email_failover_providers` | `email_sender_providers = ["ses", "sendgrid"]` |
| `email_failover_cache_ttl` | `email_health_check_ttl` |
| `email_verification_whitelist` | `email_verification_allowlist` |
| `email_sender_debug_mode` | removed; use `service_log_level = "debug"` |
| `sendgrid_api_key` | `sendgrid_email_verification_api_key` |
| `sendgrid_email_verification_enabled` | `email_verification_enabled` |
| `sendgrid_email_verification_allowlist` | `email_verification_allowlist` |

Other changes:

- Email policy results that use the v1 top-level `templateID` must move it
  under `providers.ses`, and actions other than `allow`, `deny` or `block` are
  errors. See the sender's
  [upgrade guide](https://github.com/cruxstack/cognito-custom-message-sender-go/blob/main/docs/upgrading-to-v3.md),
  and run your policy through its `devtool eval` command before you apply.
- SMS policies written for the Node.js sender keep working, including Rego v0
  syntax. The module no longer compiles them to WebAssembly.
- Both Lambdas default to `arm64`. Set `lambda_architecture = "x86_64"` to
  keep x86.
- Both Lambdas now keep events for 5 minutes and retry once. Set the
  `*_event_invoke_config` inputs to `null` for the AWS defaults.
- `service_log_level` accepts only `debug`, `info`, `warn` or `error`.
- Failed deliveries now return an error from the email Lambda, so they are
  retried and reach the failure destination.

## License

Apache-2.0. See [LICENSE](LICENSE).
