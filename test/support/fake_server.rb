require "json"
require "openssl"
require "socket"
require "timeout"
require "uri"

# Runs one CRuby or native client against a fresh HTTP server and an untrusted TLS server.
class DiscordFixture
  def initialize
    @server = TCPServer.new("127.0.0.1", 0)
    @tls = TCPServer.new("127.0.0.1", 0)
    @counts = Hash.new(0)
    @errors = Queue.new
  end

  def run(command)
    workers = [Thread.new { serve }, Thread.new { reject_tls }]
    ok = Timeout.timeout(20) do
      system(*command, address("http", @server), address("https", @tls))
    end
    raise @errors.pop unless @errors.empty?
    raise "Fake-server client failed" unless ok
    raise "Wrong count for 429 responses" unless @counts["/rate-limit"] == 3
    raise "Timed-out POST was repeated" unless @counts["/slow"] == 1
    raise "TLS connection was never attempted" unless @tls_attempted
  ensure
    workers&.each(&:kill)
    @server.close
    @tls.close
  end

  private

  def address(scheme, socket) = "#{scheme}://127.0.0.1:#{socket.addr[1]}"

  def serve
    loop do
      socket = @server.accept
      loop { break unless answer(socket) }
    ensure
      socket&.close
    end
  rescue StandardError => e
    @errors << e
  end

  def answer(socket)
    method, path = socket.gets.to_s.split
    headers = read_headers(socket)
    body = socket.read(headers.fetch("content-length", "0").to_i)
    @counts[path] += 1
    if path == "/slow"
      sleep 0.4
      return false
    end

    status, data = response(method, path, headers, body)
    keep = path == "/reuse" && @counts[path] == 1
    extra = path == "/channels/1/messages" ? "X-RateLimit-Bucket: x\r\nX-RateLimit-Remaining: 0\r\nX-RateLimit-Reset-After: 60\r\n" : ""
    extra = "X-RateLimit-Bucket: x\r\n" if path == "/channels/1/info"
    extra = "Retry-After: 15\r\n" if path == "/header"
    connection = keep ? "keep-alive" : "close"
    socket.write("HTTP/1.1 #{status} Fixture\r\n#{extra}Connection: #{connection}\r\nContent-Length: #{data.bytesize}\r\n\r\n#{data}")
    keep
  end

  def read_headers(socket)
    headers = {}
    while (line = socket.gets) && line != "\r\n"
      key, value = line.split(":", 2)
      headers[key.downcase] = value.strip
    end
    headers
  end

  def response(method, path, headers, body)
    return oauth(headers, body) if method == "POST" && path == "/oauth2/token"
    return profile(headers) if method == "GET" && path == "/v10/users/@me"

    if path.start_with?("/interactions/", "/webhooks/")
      raise "Unexpected authorization" if headers["authorization"]

      return echo(method, path, body)
    end

    raise "Wrong bot authorization" unless headers["authorization"] == "Bot fixture-secret"
    raise "Wrong bot User-Agent" unless headers["user-agent"] == "DiscordBot (https://github.com/rubyspins/spin-cord, 0.1.1)"

    return [200, '{"id":"7"}'] if path == "/users/@me/channels" && JSON.parse(body)["recipient_id"] == "8"
    return echo(method, path, body) if path.start_with?("/channels/7/", "/applications/")

    bot_response(method, path, headers, body)
  end

  def echo(method, path, body) = [200, JSON.generate([method, path, body.empty? ? {} : JSON.parse(body)])]

  def bot_response(method, path, headers, body)
    case path
    when "/channels/1/info", "/reuse", "/channels/1/messages", "/channels/2/messages" then [200, "{}"]
    when "/ok"
      unless method == "POST" && headers["content-type"] == "application/json" && JSON.parse(body) == { "content" => "test" }
        raise "Wrong JSON request"
      end

      [200, '{"id":"1"}']
    when "/empty"
      raise "Wrong pin request" unless method == "PUT" && body.empty?

      [204, ""]
    when "/header" then [429, "{}"]
    when "/global" then [429, '{"global":true,"retry_after":60}']
    when "/bad" then [400, '{"code":50035,"message":"fixture-secret"}']
    when "/unauthorized" then [401, "{}"]
    when "/closed" then [403, '{"code":50007}']
    when "/no-server" then [403, '{"code":50278}']
    when "/broken" then [503, "fixture-secret"]
    when "/invalid" then [200, "fixture-secret"]
    when "/rate-limit" then [429, '{"retry_after":0}']
    else retry_response(path)
    end
  end

  def retry_response(path)
    attempt = @counts[path]
    case path
    when "/retry" then return [429, '{"retry_after":0}'] if attempt < 3
    when "/retry-huge" then return [429, '{"retry_after":50000}'] if attempt == 1
    when "/retry-missing" then return [429, "{}"] if attempt == 1
    else raise "Unexpected fixture path"
    end
    [200, JSON.generate("attempt" => attempt)]
  end

  def oauth(headers, body)
    raise "Wrong form content type" unless headers["content-type"] == "application/x-www-form-urlencoded"

    form = URI.decode_www_form(body).to_h
    raise "Wrong credentials form" unless form.values_at("client_id", "client_secret", "grant_type") == %w[
      fixture-id fixture-secret authorization_code
    ]

    case form["code"]
    when "activity" then raise "Activity sent a callback" if form.key?("redirect_uri")
    when "browser" then raise "Wrong callback" unless form["redirect_uri"] == "https://callback.example"
    when "busy" then return [429, "{}"]
    when "wrong" then return [400, '{"error":"invalid_grant","error_description":"fixture-secret"}']
    when "wrong-scope" then return [200, '{"token_type":"Bearer","scope":"email","access_token":"fixture-token"}']
    when "unavailable" then return [503, "fixture-secret"]
    when "malformed" then return [200, "fixture-secret"]
    else raise "Unexpected code"
    end
    [200, '{"token_type":"Bearer","scope":"identify","access_token":"fixture-token"}']
  end

  def profile(headers)
    return [401, "{}"] if headers["authorization"] == "Bearer expired"
    raise "Wrong bearer authorization" unless headers["authorization"] == "Bearer fixture-token"

    [200, '{"id":"1","username":"player"}']
  end

  def reject_tls
    context = OpenSSL::SSL::SSLContext.new
    context.key = OpenSSL::PKey::RSA.generate(2048)
    context.cert = certificate(context.key)
    server = OpenSSL::SSL::SSLServer.new(@tls, context)
    socket = server.accept
    socket.close
    @errors << "Client accepted an untrusted certificate"
  rescue OpenSSL::SSL::SSLError
    @tls_attempted = true
  rescue StandardError => e
    @errors << e
  end

  def certificate(key)
    cert = OpenSSL::X509::Certificate.new
    cert.version = 2
    cert.serial = 1
    cert.subject = cert.issuer = OpenSSL::X509::Name.parse("/CN=127.0.0.1")
    cert.public_key = key.public_key
    cert.not_before = Time.now - 60
    cert.not_after = Time.now + 60
    extension = OpenSSL::X509::ExtensionFactory.new
    cert.add_extension(extension.create_extension("subjectAltName", "IP:127.0.0.1"))
    cert.sign(key, OpenSSL::Digest.new("SHA256"))
    cert
  end
end

DiscordFixture.new.run(ARGV)
