# frozen_string_literal: true

require "mail"

module Boardly
  module Notify
    # Sends reports as email over SMTP (via the `mail` gem).
    class EmailChannel
      # @param config [Hash{Symbol => Object}] SMTP settings: `:host`, `:port`,
      #   `:secure`, optional `:user`/`:pass` (already resolved from ENV), `:from`,
      #   and `:to` (Array<String> of recipients)
      def initialize(config)
        @config = config
        delivery = {
          address: config[:host], port: config[:port],
          # Implicit TLS and STARTTLS are mutually exclusive in the mail gem.
          enable_starttls_auto: !config[:secure],
          tls: config[:secure]
        }
        # Only authenticate when credentials were supplied; open relays need none.
        if config[:user]
          delivery[:user_name] = config[:user]
          delivery[:password] = config[:pass]
          delivery[:authentication] = :login
        end
        @delivery = delivery
      end

      # Channel identifier used in audit entries and log messages.
      # @return [String] always `"email"`
      def name = "email"

      # Human-readable delivery target for the audit trail.
      # @return [String] the recipient addresses, comma-separated
      def target = @config[:to].join(", ")

      # Deliver a report as a plain-text email (the Markdown is sent as-is).
      #
      # Note: this intentionally shadows `Object#send` to satisfy the channel
      # interface shared with {SlackChannel}.
      #
      # @param report [Report] the report to deliver
      # @return [Mail::Message] the delivered message
      # @raise [StandardError] on any SMTP/network failure (caught by {Notifier#broadcast})
      def send(report)
        # Locals, because the Mail.new block is instance_eval'd and cannot see ivars.
        cfg = @config
        delivery = @delivery
        mail = Mail.new do
          from    cfg[:from]
          to      cfg[:to]
          subject report.title
          body    report.markdown
          delivery_method :smtp, delivery
        end
        mail.deliver!
      end
    end
  end
end
