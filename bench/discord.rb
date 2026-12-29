gem "discordrb", "3.8.0"
require "discordrb"
require_relative "measure"

Discordrb::API.api_base = ARGV.fetch(0)
measure { JSON.parse(Discordrb::API::Channel.create_message("Bot fixture", 1, "hello", false, nil, nil, nil, { parse: [] })) }
