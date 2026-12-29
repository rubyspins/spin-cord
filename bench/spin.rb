require_relative "../lib/spin_cord"

transport = SpinCord::Transport.new(persistent: ARGV[2] == "reuse")
client = SpinCord::Client.new("fixture", api: ARGV.fetch(0), transport:)
require_relative "measure"
measure { client.send_message(1, "hello") }
transport.close
