# frozen_string_literal: true

require "net/http"
require "json"
require "uri"

module Boardly
  module Notify
    # A rendered report handed to every notification channel.
    #
    # @!attribute feature
    #   @return [String] name of the feature that produced the report (for the audit)
    # @!attribute title
    #   @return [String] short title, used as the email subject and audit detail
    # @!attribute markdown
    #   @return [String] GitHub-flavored Markdown body
    Report = Struct.new(:feature, :title, :markdown, keyword_init: true)

    # Convert the subset of GitHub-flavored Markdown we emit into Slack "mrkdwn":
    # headings -> bold, **bold** -> *bold*, [text](url) -> <url|text>.
    #
    # @param md [String] Markdown text
    # @return [String] the same text in Slack mrkdwn
    # @example
    #   Boardly::Notify.to_slack_mrkdwn("## Digest\n**3** items in [Sprint 4](https://github.com/x)")
    #   # => "*Digest*\n*3* items in <https://github.com/x|Sprint 4>"
    def self.to_slack_mrkdwn(md)
      # The `#{'#'}` interpolation is deliberate: a bare `#{1,6}` would be read as
      # Ruby interpolation, so the literal stays and the cops are silenced here.
      md.gsub(/^#{'#'}{1,6}\s+(.*)$/) { "*#{Regexp.last_match(1)}*" } # standard:disable Lint/LiteralInInterpolation, Style/StringLiteralsInInterpolation
        .gsub(/\*\*(.+?)\*\*/) { "*#{Regexp.last_match(1)}*" }
        .gsub(/\[([^\]]+)\]\(([^)]+)\)/) { "<#{Regexp.last_match(2)}|#{Regexp.last_match(1)}>" }
    end

    # Posts reports to a Slack channel via an Incoming Webhook URL.
    class SlackChannel
      # @param webhook_url [String] the Incoming Webhook URL (a secret, read from ENV)
      def initialize(webhook_url)
        @webhook_url = webhook_url
      end

      # Channel identifier used in audit entries and log messages.
      # @return [String] always `"slack"`
      def name = "slack"

      # Audit-trail target. Deliberately generic so the secret URL never lands
      # in the job summary.
      # @return [String] always `"Slack webhook"`
      def target = "Slack webhook"

      # POST the report to the webhook as a mrkdwn `text` payload.
      #
      # Note: this intentionally shadows `Object#send` to satisfy the channel
      # interface shared with {EmailChannel}.
      #
      # @param report [Report] the report to deliver
      # @return [nil]
      # @raise [RuntimeError] when Slack responds with a non-2xx status
      # @raise [StandardError] on network/URI errors (caught by {Notifier#broadcast})
      def send(report)
        uri = URI(@webhook_url)
        req = Net::HTTP::Post.new(uri)
        req["Content-Type"] = "application/json"
        req.body = JSON.generate({text: Boardly::Notify.to_slack_mrkdwn(report.markdown)})
        resp = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") { |http| http.request(req) }
        raise "Slack webhook returned #{resp.code}" unless resp.is_a?(Net::HTTPSuccess)
      end
    end
  end
end
