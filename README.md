# spin-cord

Discord bot HTTP requests, interaction verification, and OAuth2 sign-in for CRuby and Spinel.

```ruby
require "spin_cord"

bot = SpinCord::Client.new(bot_token)
SpinCord.pieces(text).each do |part|
  bot.call("POST", "/channels/#{channel_id}/messages", {"content" => part})
end

SpinCord::Interaction.signed?(public_key_hex, signature_hex, timestamp, raw_request_body)

sign_in = SpinCord::SignIn.new(client_id, client_secret)
url = sign_in.authorization_url(redirect_uri: callback, state: state)
token = sign_in.exchange(code, callback)
user = sign_in.user(token)
```

Use `require "spin_cord/client"`, `"spin_cord/interaction"`, `"spin_cord/sign_in"`, or
`"spin_cord/text"` to load one part. For an Activity, call `exchange(code)`. The caller
generates and verifies OAuth state and sets any interaction timestamp freshness policy.

The bot client returns parsed JSON or `nil` for HTTP 204. It tries up to three times for
HTTP 429, waiting at most five seconds per retry. Transport failures are never retried.
`Client::Error` exposes `status` and `code`. Codes 50007 and 50278 raise `Client::Unreachable`.
Sign-in raises `SignIn::BadCredential`, `SignIn::Unavailable`, or `SignIn::NotConfigured`.

Both clients accept an `api:` base URL and a `transport:` that implements
`request(method, url, headers, body)` and returns an object with `status` and `body`.
Status zero means the transport received no response. The default uses Net::HTTP with
timeouts and TLS verification.

`SpinCord.pieces` budgets 2,000 UTF-16 code units per message and keeps joined emoji intact.
It prefers line and word breaks and skips leading whitespace after a cut.

Run `bin/verify --spinel-root /path/to/spinel` and `bin/lint`.
