# frozen_string_literal: true

module Boardly
  # One recorded action in the audit trail.
  #
  # @!attribute [rw] feature
  #   @return [String] feature that produced the action
  # @!attribute [rw] action
  #   @return [String] short verb, e.g. "move" or "comment"
  # @!attribute [rw] target
  #   @return [String] what was acted on (issue ref, item, channel)
  # @!attribute [rw] detail
  #   @return [String] human-readable description
  # @!attribute [rw] applied
  #   @return [Boolean] false when recorded under dry-run
  Entry = Struct.new(:feature, :action, :target, :detail, :applied, keyword_init: true)

  # Collects every action a run takes (or would take, under dry-run) — the
  # "audit trail". Each action is logged as it is recorded; {#flush} writes the
  # whole trail to the Actions job summary.
  class Audit
    # @param dry_run [Boolean] whether recorded actions are only simulated
    def initialize(dry_run)
      @dry_run = dry_run
      @entries = []
    end

    # Record one action *before* performing the mutation, so the trail is
    # identical whether or not dry-run suppresses the change.
    #
    # @param feature [String] feature recording the action
    # @param action [String] short verb for the action
    # @param target [String] what is acted on
    # @param detail [String] human-readable description
    # @return [void]
    def record(feature, action, target, detail)
      @entries << Entry.new(feature: feature, action: action, target: target, detail: detail, applied: !@dry_run)
      prefix = @dry_run ? "[dry-run] would " : ""
      puts "#{prefix}#{feature} · #{action} · #{target} — #{detail}"
    end

    # @return [Integer] number of actions recorded so far
    def count = @entries.length

    # Render the accumulated actions as a Markdown table into the job summary.
    # A no-op when GITHUB_STEP_SUMMARY is unset (e.g. local runs).
    #
    # @param project_title [String] project name shown in the summary heading
    # @return [void]
    def flush(project_title)
      summary = ENV["GITHUB_STEP_SUMMARY"]
      return if summary.nil? || summary.empty?

      out = +"## Boardly\n\n"
      if @entries.empty?
        out << "No actions taken on **#{project_title}**.\n"
      else
        note = @dry_run ? " _(dry-run — nothing was changed)_" : ""
        out << "#{@entries.length} action(s) on **#{project_title}**#{note}\n\n"
        out << "| Feature | Action | Target | Detail | Applied |\n|---|---|---|---|---|\n"
        @entries.each do |e|
          out << "| #{e.feature} | #{e.action} | #{escape(e.target)} | #{escape(e.detail)} | #{e.applied ? "yes" : "dry-run"} |\n"
        end
      end
      File.write(summary, out, mode: "a")
    end

    private

    def escape(text) = text.to_s.gsub("|", "\\|").gsub("\n", " ")
  end
end
