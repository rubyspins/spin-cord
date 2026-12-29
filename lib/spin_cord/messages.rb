# frozen_string_literal: true

module SpinCord
  def self.embed(title:, description: nil, color: nil, fields: [])
    data = { "title" => title }
    data["description"] = description if description
    data["color"] = color if color
    data["fields"] = fields unless fields.empty?
    data
  end

  def self.poll(question, answers, duration: 24, multiselect: nil)
    raise ArgumentError, "expected 2 to 10 answers" unless (2..10).cover?(answers.size)
    raise ArgumentError, "expected 1 to 768 hours" unless (1..768).cover?(duration)

    { "question" => { "text" => question }, "duration" => duration, "allow_multiselect" => multiselect == true,
      "layout_type" => 1, "answers" => answers.map { |text| { "poll_media" => { "text" => text } } } }
  end

  def self.message(content, embeds, poll)
    payload = { "allowed_mentions" => { "parse" => [] } }
    payload["content"] = content if content
    payload["embeds"] = embeds if embeds
    payload["poll"] = poll if poll
    payload
  end

  class Client
    def send_message(channel, content = nil, embeds: nil, poll: nil)
      call("POST", "/channels/#{channel}/messages", SpinCord.message(content, embeds, poll))
    end

    def send_dm(user, content, embeds: nil)
      channel = call("POST", "/users/@me/channels", { "recipient_id" => user.to_s })
      send_message(channel.fetch("id"), content, embeds:)
    end

    def reply(channel, id, content)
      body = SpinCord.message(content, nil, nil)
      body["message_reference"] = { "message_id" => id.to_s }
      call("POST", "/channels/#{channel}/messages", body)
    end

    def edit_message(channel, id, content, embeds: nil) = call("PATCH", "/channels/#{channel}/messages/#{id}", SpinCord.message(content, embeds, nil))

    def delete_message(channel, id) = call("DELETE", "/channels/#{channel}/messages/#{id}")

    def pin(channel, id) = call("PUT", "/channels/#{channel}/messages/pins/#{id}")

    def unpin(channel, id) = call("DELETE", "/channels/#{channel}/messages/pins/#{id}")

    def react(channel, id, emoji)
      encoded = URI.encode_www_form_component(emoji).gsub("+", "%20")
      call("PUT", "/channels/#{channel}/messages/#{id}/reactions/#{encoded}/@me")
    end

    def register_command(application, name, description, guild: nil, options: [])
      scope = guild ? "/guilds/#{guild}" : ""
      call("POST", "/applications/#{application}#{scope}/commands",
        { "type" => 1, "name" => name, "description" => description, "options" => options })
    end

    def respond(id, token, content, ephemeral: nil) = callback(id, token, 4, SpinCord.message(content, nil, nil), ephemeral)

    def defer(id, token, ephemeral: nil) = callback(id, token, 5, {}, ephemeral)

    private

    def callback(id, token, type, data, ephemeral)
      data["flags"] = 64 if ephemeral
      perform("POST", "/interactions/#{id}/#{token}/callback", { "type" => type, "data" => data }, false)
    end
  end

  # Execute a webhook using its URL as the only credential.
  class Webhook
    def initialize(url, transport: Transport.new) = @client = Client.new("", api: url, transport:)

    def inspect = "#<SpinCord::Webhook>"

    def execute(content = nil, embeds: nil, poll: nil, wait: nil)
      @client.call("POST", wait ? "?wait=true" : "", SpinCord.message(content, embeds, poll))
    end
  end
end
