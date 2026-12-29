# frozen_string_literal: true

require "json"

module SpinCord
  # A client's routes share Discord buckets within each major resource.
  class Limits
    def initialize
      @routes = {}
      @until = {}
      @global = 0.0
    end

    def inspect = "#<SpinCord::Limits>"

    def route(method, path)
      parts = path.split("?").first.to_s.split("/")
      major = %w[channels guilds webhooks].include?(parts[1]) ? parts[2].to_s : ""
      # Interaction and webhook tokens must never become cache keys.
      parts[3] = ":token" if %w[interactions webhooks].include?(parts[1]) && parts.length > 3
      template = parts.join("/").gsub(%r{/\d+(?=/|$)}, "/:id").sub(%r{/reactions/.*}, "/reactions")
      [major, "#{method} #{template}"]
    end

    def remaining(route)
      deadline = @until.fetch(key(route), 0.0)
      [deadline, @global].max - now
    end

    def record(route, answer)
      prune
      headers = answer.headers
      bucket = headers["x-ratelimit-bucket"]
      @routes[route.last] = bucket if bucket
      if answer.status == 429
        delay, global = retry_info(answer)
        if global
          @global = now + delay
        else
          @until[key(route)] = now + delay
        end
        return delay
      end
      @until[key(route)] = now + headers["x-ratelimit-reset-after"].to_s.to_f if headers["x-ratelimit-remaining"] == "0"
      0.0
    end

    private

    def prune
      return if @until.size < 1024

      time = now
      @until.delete_if { |_, deadline| deadline <= time }
    end

    def key(route) = "#{route.first}:#{@routes.fetch(route.last, route.last)}"
    def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    def retry_info(answer)
      data = parsed(answer.body)
      seconds = data["retry_after"]
      header = answer.headers["retry-after"]
      delay = seconds.is_a?(Integer) || seconds.is_a?(Float) ? seconds.to_f : 1.0
      delay = [delay, header.to_f].max if header
      [[delay, 0.0].max, data["global"] == true || answer.headers["x-ratelimit-global"] == "true"]
    end

    def parsed(body)
      data = JSON.parse(body)
      data.is_a?(Hash) ? data : {}
    rescue JSON::ParserError
      {}
    end
  end
end
