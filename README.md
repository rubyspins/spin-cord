# spin-cord

Discord HTTP tools for CRuby and Spinel. Install with `gem install spin-cord`.
This release covers REST and incoming HTTP interactions. Gateway events, voice and sharding are outside its scope.

```ruby
require "spin_cord"

bot = SpinCord::Client.new(bot_token)
card = SpinCord.embed(title: "Meetup", description: "Pick a day")
vote = SpinCord.poll("When?", %w[Friday Saturday], duration: 12)
message = bot.send_message(channel_id, embeds: [card], poll: vote)
bot.react(channel_id, message.fetch("id"), "👍")
bot.send_dm(user_id, "Thanks!")
SpinCord::Webhook.new(webhook_url).execute("Voting started", wait: true)
```

Use `reply(channel, id, text)`, `edit_message(channel, id, text)`, `delete_message(channel, id)`,
`pin(channel, id)` and `unpin(channel, id)` on the bot. Message helpers disable automatic mentions.
`SpinCord.pieces(text)` splits at grapheme boundaries within 2,000 UTF-16 units,
prefers line and word breaks and skips leading whitespace after a cut.

## Slash commands and sign-in

Register once with `bot.register_command(application_id, "hello", "Say hello", guild: guild_id)`.
Omit `guild:` for a global command. Reuse a verifier across requests.

```ruby
verifier = SpinCord::Interaction::Verifier.new(public_key_hex)
# Inside the request handler, check freshness and reject invalid signatures before parsing.
raise "Invalid signature" unless verifier.signed?(signature_hex, timestamp, raw_request_body)
event = JSON.parse(raw_request_body)
if event["type"] == 2
  bot.respond(event.fetch("id"), event.fetch("token"), "Hello", ephemeral: true)
end
```

Use `bot.defer(id, token)` instead for a deferred acknowledgement. Handle Discord's PING
with an inline type 1 response. For one-off checks use
`SpinCord::Interaction.signed?(public_key_hex, signature_hex, timestamp, raw_request_body)`.

```ruby
sign_in = SpinCord::SignIn.new(client_id, client_secret)
url = sign_in.authorization_url(redirect_uri: callback, state: state)
# Verify state on return before exchanging the code.
token = sign_in.exchange(code, callback)
user = sign_in.user(token)
```

For an Activity, use `exchange(code)`. Sign-in raises `SignIn::BadCredential`,
`SignIn::Unavailable` (including HTTP 429) or `SignIn::NotConfigured`.

## HTTP behavior

`bot.call(method, path, body = nil)` returns parsed JSON or nil for HTTP 204.
Each client serializes requests and tracks global and resource bucket limits.
HTTP 429 gets at most three attempts. Longer waits than five seconds or exhausted
attempts raise `Client::RateLimited` with `retry_after` in seconds.
Transport errors are never retried. `Client::Error` exposes `status` (zero for no response)
and `code`. Codes 50007 and 50278 raise `Client::Unreachable`.

Pass `transport: SpinCord::Transport.new(persistent: true)` for Net::HTTP session reuse.
Call `close` on the transport when done. The default opens a connection per request
with timeouts and TLS verification. Bot and sign-in clients accept `api:` and an injectable
transport implementing `request(method, url, headers, body)`. Return an object with
`status` and `body`, or `SpinCord::Answer.new(status, body, lowercase_headers)` for rate limits.

Run `bin/verify --spinel-root /path/to/spinel` and `bin/lint`.
See the [discordrb benchmark](https://github.com/rubyspins/spin-cord/tree/main/bench).
