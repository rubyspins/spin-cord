# frozen_string_literal: true

module SpinCord
  # Cuts at grapheme boundaries and measures the budget in UTF-16 code units.
  module Text
    SPACE = /\A[\u0009-\u000D\u0020\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF]+\z/

    def self.pieces(text, limit)
      raise ArgumentError, "message limit must be positive" unless limit.positive?

      clusters = text.grapheme_clusters
      start = 0
      parts = []
      while start < clusters.length
        finish = cut_at(clusters, start, limit)
        parts << clusters[start...finish].join
        start = finish
        start += 1 while start < clusters.length && clusters[start].match?(SPACE)
      end
      parts
    end

    def self.cut_at(clusters, start, limit)
      finish, breaks = fitting_prefix(clusters, start, limit)
      raise ArgumentError, "one grapheme exceeds the message limit" if finish == start
      return finish if finish == clusters.length

      breaks["\n"] || breaks[" "] || finish
    end

    def self.fitting_prefix(clusters, start, limit)
      units = 0
      breaks = {}
      at = start
      while at < clusters.length
        cluster = clusters[at]
        mark = break_marker(cluster)
        breaks[mark] = at if mark && units * 5 >= limit * 3
        units += width(cluster)
        break if units > limit

        at += 1
      end
      [at, breaks]
    end

    def self.break_marker(cluster)
      case cluster
      when "\r\n", "\n" then "\n"
      when " " then " "
      end
    end

    def self.width(cluster) = cluster.codepoints.sum { |point| point > 0xFFFF ? 2 : 1 }

    private_class_method :cut_at, :fitting_prefix, :break_marker, :width
  end

  def self.pieces(text, limit = 2000) = Text.pieces(text, limit)
end
