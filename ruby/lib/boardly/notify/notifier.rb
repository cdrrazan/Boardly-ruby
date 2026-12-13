# frozen_string_literal: true

require_relative "slack"

module Boardly
  module Notify
    # Fans a Report out to every configured external channel. Records each
    # delivery in the audit trail, honors dry_run, and never lets one channel's
    # failure abort the run (or the other channels).
    class Notifier
      # @param channels [Array<SlackChannel, EmailChannel>] delivery channels;
      #   anything responding to `name`, `target` and `send(report)` works
      # @param dry_run [Boolean] when true, record deliveries but send nothing
      # @param audit [Boardly::Audit] the action trail each delivery is recorded in
      def initialize(channels, dry_run, audit)
        @channels = channels
        @dry_run = dry_run
        @audit = audit
      end

      # @return [Integer] number of configured channels
      def channel_count = @channels.length

      # Send a report to every channel. Each delivery is audited before it is
      # attempted, so the trail is identical under dry-run.
      #
      # A channel failure is logged as a `::warning::` and swallowed: a broken
      # webhook must not fail the feature that produced the report.
      #
      # @param report [Report] the report to deliver
      # @return [Array] the channel list (return value of `each`; not meaningful)
      def broadcast(report)
        @channels.each do |ch|
          @audit.record(report.feature, "notify:#{ch.name}", ch.target, report.title)
          next if @dry_run

          begin
            ch.send(report)
          rescue StandardError => e
            puts "::warning::Notification via #{ch.name} failed: #{e.message}"
          end
        end
      end

      # Build a Notifier from config. Secrets (webhook URL, SMTP credentials) are
      # read from ENV vars named in the config — never from the config file.
      #
      # An enabled Slack channel whose webhook env var is empty is skipped with a
      # warning rather than failing the run.
      #
      # @param cfg [Boardly::Config] validated config; reads `notifications`
      # @param env [Hash{String => String}] environment to resolve secrets from (usually `ENV`)
      # @param dry_run [Boolean] passed through to {#initialize}
      # @param audit [Boardly::Audit] passed through to {#initialize}
      # @return [Notifier] a notifier over every enabled, usable channel (possibly none)
      def self.build(cfg, env, dry_run, audit)
        channels = []
        n = cfg.notifications || {}

        if n.dig(:slack, :enabled)
          url = env[n.dig(:slack, :webhook_env)]
          if url.nil? || url.empty?
            puts %(::warning::Slack notifications enabled but env var "#{n.dig(:slack, :webhook_env)}" is empty; skipping Slack.)
          else
            channels << SlackChannel.new(url)
          end
        end

        if n.dig(:email, :enabled)
          # Lazy-loaded so the `mail` gem is only required when email is enabled.
          require_relative "email"
          e = n[:email]
          channels << EmailChannel.new(
            host: e[:host], port: e[:port], secure: e[:secure],
            user: e[:user_env] && env[e[:user_env]], pass: e[:password_env] && env[e[:password_env]],
            from: e[:from], to: e[:to]
          )
        end

        new(channels, dry_run, audit)
      end
    end
  end
end
