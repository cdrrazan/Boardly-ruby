# frozen_string_literal: true

require_relative "../notify/slack"

module Boardly
  module Features
    # Post a report to GitHub (a comment on a fixed issue or a fresh issue) and
    # then broadcast it to any configured external channels (Slack/email).
    #
    # Not a runnable feature itself: a shared helper used by {Digest} and
    # {Standup}, configured through each feature's `post_to` block.
    module Post
      module_function

      # Post a report to GitHub, then broadcast it to external channels.
      #
      # When `target[:issue]` is set the body is added as a comment on that
      # issue; otherwise a new issue is created titled `create_issue_title`
      # (falling back to `fallback_title`) with `target[:labels]`. The GitHub
      # action is recorded to the audit first and skipped under dry-run; the
      # notifier is always called and applies dry-run itself.
      #
      # @param ctx [Boardly::RunContext] the shared run context; `run_repo`
      #   names the repository the report is posted to
      # @param target [Hash{Symbol => Object}] the validated `post_to` config:
      #   `:issue`, `:create_issue_title`, `:labels`
      # @param feature [String] feature name used in the audit and the report
      # @param fallback_title [String] title for the audit, notifications and,
      #   when no `create_issue_title` is set, the new issue
      # @param body [String] the report body in Markdown
      # @return [void]
      # @raise [Boardly::GitHub::ApiError] if the comment or issue creation fails
      # @example Comment a digest on issue #12
      #   Post.report(ctx, { issue: 12, labels: [] }, "digest", "Sprint digest — S5", markdown)
      def report(ctx, target, feature, fallback_title, body)
        owner = ctx.run_repo[:owner]
        repo = ctx.run_repo[:repo]

        if !target[:issue].nil?
          ctx.audit.record(feature, "comment", "#{owner}/#{repo}##{target[:issue]}", fallback_title)
          ctx.client.comment(owner, repo, target[:issue], body) unless ctx.dry_run
        else
          title = target[:create_issue_title] || fallback_title
          ctx.audit.record(feature, "create-issue", "#{owner}/#{repo}", title)
          ctx.client.create_issue(owner, repo, title, body, target[:labels]) unless ctx.dry_run
        end

        ctx.notifier.broadcast(Notify::Report.new(feature: feature, title: fallback_title, markdown: body))
      end
    end
  end
end
