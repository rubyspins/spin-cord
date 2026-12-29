require_relative "../../lib/spin_cord"

def check(actual, expected)
  raise "Expected #{expected.inspect}, got #{actual.inspect}" unless actual == expected
end

def failure(klass)
  yield
  raise "Expected a Discord error"
rescue klass => e
  raise "An error leaked request data" if e.message.include?("fixture-secret") || e.cause

  e
end

api = ARGV.fetch(0)
tls = ARGV.fetch(1)
client = SpinCord::Client.new("fixture-secret", api:)
check(client.inspect.include?("fixture-secret"), false)
check(client.call("POST", "/ok", { "content" => "test" }), { "id" => "1" })
check(client.call("PUT", "/empty"), nil)
{ "/bad" => [400, 50_035], "/unauthorized" => [401, nil], "/broken" => [503, nil], "/invalid" => [200, nil] }.each do |path, expected|
  error = failure(SpinCord::Client::Error) { client.call("POST", path) }
  check([error.status, error.code], expected)
end
{ "/closed" => 50_007, "/no-server" => 50_278 }.each do |path, code|
  error = failure(SpinCord::Client::Unreachable) { client.call("POST", path) }
  check([error.status, error.code], [403, code])
end

check(client.call("POST", "/retry"), { "attempt" => 3 })
check(failure(SpinCord::Client::Error) { client.call("POST", "/rate-limit") }.status, 429)
check(failure(SpinCord::Client::RateLimited) { client.call("POST", "/retry-huge") }.retry_after, 50_000.0)
check(SpinCord::Answer.new(200, "fixture-secret").inspect.include?("fixture-secret"), false)
session = SpinCord::Transport.new(persistent: true)
pooled = SpinCord::Client.new("fixture-secret", api:, transport: session)
2.times { check(pooled.call("GET", "/reuse"), {}) }
session.close
check(failure(SpinCord::Client::RateLimited) { client.call("GET", "/header") }.retry_after, 15.0)
check(client.call("GET", "/channels/1/info"), {})
check(client.call("GET", "/channels/1/messages"), {})
failure(SpinCord::Client::RateLimited) { client.call("GET", "/channels/1/info") }
failure(SpinCord::Client::RateLimited) { client.call("GET", "/channels/1/messages") }
check(client.call("GET", "/channels/2/messages"), {})
check(client.call("POST", "/retry-missing"), { "attempt" => 2 })
short = SpinCord::Transport.new(0.15)
timed = SpinCord::Client.new("fixture-secret", api:, transport: short)
check(failure(SpinCord::Client::Error) { timed.call("POST", "/slow") }.status, 0)
untrusted = SpinCord::Client.new("fixture-secret", api: tls, transport: short)
check(failure(SpinCord::Client::Error) { untrusted.call("POST", "/ok") }.status, 0)

sign_in = SpinCord::SignIn.new("fixture-id", "fixture-secret", api:, authorize: "#{api}/authorize")
check(sign_in.inspect.include?("fixture-secret"), false)
check(sign_in.authorization_url(redirect_uri: "https://callback.example/?a=b", state: "a+b", prompt: "consent"),
  "#{api}/authorize?client_id=fixture-id&redirect_uri=https%3A%2F%2Fcallback.example%2F%3Fa%3Db&response_type=code&scope=identify&state=a%2Bb&prompt=consent")
check(sign_in.exchange("activity"), "fixture-token")
check(sign_in.exchange("browser", "https://callback.example"), "fixture-token")
check(sign_in.user("fixture-token"), { "id" => "1", "username" => "player" })
check(failure(SpinCord::SignIn::BadCredential) { sign_in.exchange("wrong") }.status, 400)
check(failure(SpinCord::SignIn::BadCredential) { sign_in.exchange("wrong-scope") }.status, 200)
check(failure(SpinCord::SignIn::BadCredential) { sign_in.user("expired") }.status, 401)
check(failure(SpinCord::SignIn::Unavailable) { sign_in.exchange("unavailable") }.status, 503)
check(failure(SpinCord::SignIn::Unavailable) { sign_in.exchange("malformed") }.status, 200)
check(failure(SpinCord::SignIn::Unavailable) { sign_in.exchange("busy") }.status, 429)
puts "HTTP and OAuth fake-server checks passed"

safe = { "allowed_mentions" => { "parse" => [] }, "content" => "hi" }
check(client.send_dm(8, "hi"), ["POST", "/channels/7/messages", safe])
check(client.reply(7, 9, "hi")[2], safe.merge("message_reference" => { "message_id" => "9" }))
check(client.edit_message(7, 9, "hi"), ["PATCH", "/channels/7/messages/9", safe])
check(client.delete_message(7, 9), ["DELETE", "/channels/7/messages/9", {}])
check(client.pin(7, 9), ["PUT", "/channels/7/messages/pins/9", {}])
check(client.unpin(7, 9), ["DELETE", "/channels/7/messages/pins/9", {}])
check(client.react(7, 9, "😀"), ["PUT", "/channels/7/messages/9/reactions/%F0%9F%98%80/@me", {}])
poll = SpinCord.poll("Day?", %w[Mon Tue])
embed = SpinCord.embed(title: "Schedule", color: 1)
sent = client.send_message(7, embeds: [embed], poll:)[2]
check(sent["poll"]["answers"].last, { "poll_media" => { "text" => "Tue" } })
check(sent["embeds"], [{ "title" => "Schedule", "color" => 1 }])
check(client.register_command(1, "go", "Start", guild: 2)[1], "/applications/1/guilds/2/commands")
check(client.register_command(1, "go", "Start")[1], "/applications/1/commands")
check(client.respond(1, "fixture-secret", "hi", ephemeral: true),
  ["POST", "/interactions/1/fixture-secret/callback", { "type" => 4, "data" => safe.merge("flags" => 64) }])
check(client.defer(1, "fixture-secret")[2], { "type" => 5, "data" => {} })
hook = SpinCord::Webhook.new("#{api}/webhooks/1/fixture-secret")
check(hook.inspect.include?("fixture-secret"), false)
check(hook.execute("hi", wait: true), ["POST", "/webhooks/1/fixture-secret?wait=true", safe])
failure(SpinCord::Client::RateLimited) { client.call("GET", "/global") }
failure(SpinCord::Client::RateLimited) { client.call("PUT", "/empty") }
puts "Message, command and webhook checks passed"
