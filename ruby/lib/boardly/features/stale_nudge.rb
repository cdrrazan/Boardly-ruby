# frozen_string_literal: true

require "time"
require_relative "../util/project"
require_relative "../util/dates"
require_relative "../notify/slack"

module Boardly
  module Features
    # Stale-card nudges: @-mention owners when a card sits in a status too long.
    # A hidden marker prevents re-nudging until the status changes.
    #
    # Driven by `features.stale_nudge` (`staleNudge`): `rules`, each with
    # `status`, `days`, `notify` and an optional `message` template that may
    # use `{status}`, `{days}`, `{number}` and `{title}`.
    module StaleNudge
      module_function

      # Hidden HTML comment that tags a nudge for one status.
      #
      # @param status [String] the status name; lowercased in the marker
      # @return [String] the marker comment
      def marker(status) = "<!-- boardly:stale-nudge:#{status.downcase} -->"

      # Comment on, and broadcast, every card that has outstayed its status rule.
      #
      # A card is skipped when it was already nudged since its last status
      # change. Each nudge is recorded to the audit before commenting; the
      # comment is skipped under dry-run, while the notifier applies dry-run
      # itself. Existing comments are still read under dry-run.
      #
      # @param ctx [Boardly::RunContext] the shared run context
      # @return [void]
      # @raise [Boardly::GitHub::ApiError] if listing or posting comments fails
      def run(ctx)
        cfg = ctx.cfg
        graph = ctx.graph
        rules = cfg.features[:stale_nudge][:rules]
        if rules.empty?
          puts "stale-nudge: no rules configured."
          return
        end

        graph.items.each do |item|
          content = item.content
          next unless content

          status = Util::Project.status_of(item, cfg)
          next unless status

          rule = rules.find { |r| r[:status].downcase == status.downcase }
          next unless rule

          since = Util::Project.status_updated_at(item, cfg) || item.updated_at
          age = Util::Dates.days_between(since, ctx.now)
          next if age < rule[:days]

          existing = ctx.client.list_comments(content.repo_owner, content.repo_name, content.number)
          already = existing.any? { |c| c[:body].include?(marker(status)) && Time.iso8601(c[:created_at]) >= Time.iso8601(since) }
          next if already

          mentions = resolve_mentions(rule[:notify], content.assignees, content.reviewers || [])
          template = rule[:message] || "This item has been in **{status}** for {days} day(s) with no status change. Any update?"
          body = "#{marker(status)}\n#{fill(template, status: status, days: age.floor, number: content.number, title: content.title)}"
          body += "\n\n#{mentions}" unless mentions.empty?

          label = "##{content.number} #{content.title}"
          ctx.audit.record("stale-nudge", "comment", label, %(in "#{status}" for #{age.floor}d#{", pinged #{mentions}" unless mentions.empty?}))
          ctx.client.comment(content.repo_owner, content.repo_name, content.number, body) unless ctx.dry_run

          ctx.notifier.broadcast(Notify::Report.new(
            feature: "stale-nudge",
            title: "Stale card: #{label}",
            markdown: "⏳ [##{content.number}](#{content.url}) **#{content.title}** has been in **#{status}** for #{age.floor} day(s)#{" — #{mentions}" unless mentions.empty?}."
          ))
        end
      end

      # `notify` is a bare token ("assignees" or "reviewers") or a list mixing
      # those tokens with explicit logins. "assignees" expands to the item's
      # assignees; "reviewers" expands to the card's pending review requests,
      # falling back to the assignees when none are pending — so a stuck card
      # never nudges nobody:
      #   notify: reviewers
      #   notify: [reviewers, eng-manager]
      #
      # @param notify [String, Array<String>] a token or a list of tokens/logins
      # @param assignees [Array<String>] the item's assignee logins
      # @param reviewers [Array<String>] logins with pending review requests
      # @return [String] space-separated, de-duplicated `@login` mentions;
      #   empty when nobody resolves
      # @example
      #   resolve_mentions(%w[reviewers lead], ["ana"], [])  #=> "@ana @lead"
      def resolve_mentions(notify, assignees, reviewers = [])
        expand = lambda do |token|
          case token
          when "assignees" then assignees
          when "reviewers" then reviewers.empty? ? assignees : reviewers
          else [token]
          end
        end
        tokens = notify.is_a?(Array) ? notify : [notify]
        logins = tokens.flat_map(&expand)
        logins.map { |l| "@#{l.sub(/\A@/, "")}" }.uniq.join(" ")
      end

      # Replace `{name}` placeholders in a message template.
      #
      # @param template [String] the message template
      # @param vars [Hash{Symbol => Object}] placeholder values
      # @return [String] the filled message; unknown placeholders are kept as-is
      # @example
      #   fill("In {status} for {days}d", status: "Review", days: 3)  #=> "In Review for 3d"
      def fill(template, vars)
        template.gsub(/\{(\w+)\}/) { vars.key?(Regexp.last_match(1).to_sym) ? vars[Regexp.last_match(1).to_sym].to_s : "{#{Regexp.last_match(1)}}" }
      end
    end
  end
end
