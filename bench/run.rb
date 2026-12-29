require "socket"
require "json"
require "open3"

def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

def read_request(socket)
  headers = {}
  while (header = socket.gets) && header != "\r\n"
    name, value = header.split(":", 2)
    headers[name.downcase] = value.strip
  end
  body = JSON.parse(socket.read(headers.fetch("content-length").to_i))
  raise "wrong message" unless body["content"] == "hello" && body.dig("allowed_mentions", "parse") == []
  raise "wrong auth" unless headers["authorization"] == "Bot fixture"

  headers
end

def serve(socket)
  while (line = socket.gets)
    raise line unless line.start_with?("POST /channels/1/messages ")

    headers = read_request(socket)
    close = headers["connection"].to_s.downcase == "close"
    data = '{"id":"1","content":"hello","channel_id":"1"}'
    socket.write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: #{data.bytesize}\r\n" \
      "Connection: #{close ? "close" : "keep-alive"}\r\n\r\n#{data}")
    break if close
  end
ensure
  socket.close
end

def timed(command)
  flag = RUBY_PLATFORM.include?("darwin") ? "-l" : "-v"
  output, errors, status = Open3.capture3("/usr/bin/time", flag, *command)
  raise errors unless status.success?

  rss = flag == "-l" ? errors[/(\d+)\s+maximum resident set size/, 1] : errors[/Maximum resident set size .*?: (\d+)/, 1]
  [output.lines.last.split.map(&:to_f), Float(rss) / (flag == "-l" ? 1_048_576 : 1024)]
end

def listen(server)
  Thread.new do
    loop do
      socket = server.accept
      yield
      serve(socket)
    end
  end
end

def sample(command, mode, count)
  server = TCPServer.new("127.0.0.1", 0)
  url = "http://127.0.0.1:#{server.addr[1]}"
  connections = 0
  start = now
  first = nil
  worker = listen(server) do
    first ||= now
    connections += 1
  end
  worker.abort_on_exception = true
  metrics, rss = timed([*command, url, count, mode])
  [*metrics, (first - start) * 1000, rss, connections]
ensure
  worker&.kill
  server.close
end

native = ARGV.fetch(0)
runs = Integer(ENV.fetch("RUNS", "5"))
count = ENV.fetch("N", "1000")
puts "#{RUBY_DESCRIPTION}, #{File.size(native)} native bytes, #{runs} x #{count} sends"
puts "client mode sends/s p95-ms startup-ms peak-MiB connections"
{ "discordrb" => [RbConfig.ruby, "bench/discord.rb"], "CRuby" => [RbConfig.ruby, "bench/spin.rb"], "Spinel" => [native] }.each do |name, command|
  (name == "discordrb" ? ["default"] : %w[default reuse]).each do |mode|
    samples = Array.new(runs) { sample(command, mode, count) }
    puts [name, mode, *samples.transpose.map { |column| column.sort[runs / 2].round(3) }].join(" ")
  end
end
