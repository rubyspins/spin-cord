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
check(client.call("POST", "/retry-huge"), { "attempt" => 2 })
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
puts "HTTP and OAuth fake-server checks passed"
