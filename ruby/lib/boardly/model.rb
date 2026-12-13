# frozen_string_literal: true

module Boardly
  # Normalized view of a Projects (v2) board, decoupled from the raw GraphQL shape.
  # Mirrors the TypeScript `types.ts` model.

  # One iteration (sprint) of an iteration field.
  #
  # @!attribute [rw] id
  #   @return [String] iteration ID
  # @!attribute [rw] title
  #   @return [String] iteration title, e.g. "Sprint 12"
  # @!attribute [rw] start_date
  #   @return [String] start date as YYYY-MM-DD
  # @!attribute [rw] duration
  #   @return [Integer] length in days
  IterationInfo = Struct.new(:id, :title, :start_date, :duration, keyword_init: true)

  # A project field definition.
  #
  # @!attribute [rw] id
  #   @return [String] field node ID
  # @!attribute [rw] name
  #   @return [String] field name as shown on the board
  # @!attribute [rw] data_type
  #   @return [String] GitHub's dataType as returned (SINGLE_SELECT, ITERATION,
  #     NUMBER, TEXT, DATE, ...), or OTHER when GitHub omits it
  # @!attribute [rw] options
  #   @return [Array<Hash{Symbol => String}>, nil] `{ id:, name: }` per option; single-select only
  # @!attribute [rw] iterations
  #   @return [Array<IterationInfo>, nil] current and upcoming iterations; iteration fields only
  # @!attribute [rw] completed_iterations
  #   @return [Array<IterationInfo>, nil] past iterations, most recent first; iteration fields only
  ProjectField = Struct.new(
    :id, :name, :data_type, :options, :iterations, :completed_iterations,
    keyword_init: true
  )

  # Value of a single-select field on an item: the option's name and ID.
  SingleSelectValue = Struct.new(:name, :option_id, keyword_init: true)
  # Value of an iteration field on an item: the iteration's title and ID.
  IterationValue    = Struct.new(:title, :iteration_id, keyword_init: true)

  # One field's value on an item. Exactly one of
  # single_select/iteration/number/text/date is set.
  #
  # @!attribute [rw] field_name
  #   @return [String] name of the field this value belongs to
  # @!attribute [rw] updated_at
  #   @return [String] ISO-8601 time the value last changed
  # @!attribute [rw] single_select
  #   @return [SingleSelectValue, nil]
  # @!attribute [rw] iteration
  #   @return [IterationValue, nil]
  # @!attribute [rw] number
  #   @return [Numeric, nil]
  # @!attribute [rw] text
  #   @return [String, nil]
  # @!attribute [rw] date
  #   @return [String, nil] YYYY-MM-DD
  FieldValue = Struct.new(
    :field_name, :updated_at, :single_select, :iteration, :number, :text, :date,
    keyword_init: true
  )

  # Sub-issue progress of an issue: total, completed count, and percent completed.
  SubIssues = Struct.new(:total, :completed, :percent_completed, keyword_init: true)
  # Reference to an issue's parent issue.
  ParentRef = Struct.new(:number, :title, :url, keyword_init: true)

  # The Issue or PullRequest behind a project item.
  #
  # @!attribute [rw] type
  #   @return [String] "Issue" or "PullRequest"
  # @!attribute [rw] node_id
  #   @return [String] GraphQL node ID
  # @!attribute [rw] state
  #   @return [String] GitHub state, e.g. OPEN, CLOSED, MERGED
  # @!attribute [rw] merged
  #   @return [Boolean, nil] PRs only
  # @!attribute [rw] closed_at
  #   @return [String, nil] ISO-8601 close time
  # @!attribute [rw] repo_owner
  #   @return [String] repository owner login
  # @!attribute [rw] repo_name
  #   @return [String] repository name
  # @!attribute [rw] assignees
  #   @return [Array<String>] assignee logins
  # @!attribute [rw] labels
  #   @return [Array<String>] label names
  # @!attribute [rw] reviewers
  #   @return [Array<String>] pending requested reviewers (logins or org/team slugs)
  # @!attribute [rw] sub_issues
  #   @return [SubIssues, nil] issues only
  # @!attribute [rw] parent
  #   @return [ParentRef, nil] issues only
  IssueContent = Struct.new(
    :type, :node_id, :number, :title, :url, :state, :merged, :closed_at,
    :updated_at, :repo_owner, :repo_name, :assignees, :labels, :reviewers, :sub_issues, :parent,
    keyword_init: true
  )

  # One card on the board.
  #
  # @!attribute [rw] id
  #   @return [String] project item ID (not the issue's node ID)
  # @!attribute [rw] updated_at
  #   @return [String] ISO-8601 time the item last changed
  # @!attribute [rw] field_values
  #   @return [Array<FieldValue>]
  # @!attribute [rw] content
  #   @return [IssueContent, nil] nil for draft issues and inaccessible content
  ProjectItem = Struct.new(:id, :updated_at, :field_values, :content, keyword_init: true)

  # The whole project as fetched once per run.
  #
  # @!attribute [rw] id
  #   @return [String] project node ID
  # @!attribute [rw] title
  #   @return [String]
  # @!attribute [rw] fields
  #   @return [Array<ProjectField>]
  # @!attribute [rw] items
  #   @return [Array<ProjectItem>]
  ProjectGraph = Struct.new(:id, :title, :fields, :items, keyword_init: true)

  # Everything a feature needs to run. Built once per invocation.
  #
  # @!attribute [rw] cfg
  #   @return [Config]
  # @!attribute [rw] client
  #   @return [GitHub::Client]
  # @!attribute [rw] graph
  #   @return [ProjectGraph]
  # @!attribute [rw] audit
  #   @return [Audit]
  # @!attribute [rw] notifier
  #   @return [Notify::Notifier]
  # @!attribute [rw] dry_run
  #   @return [Boolean]
  # @!attribute [rw] now
  #   @return [Time] run start time, UTC
  # @!attribute [rw] run_repo
  #   @return [Hash{Symbol => String}] `{ owner:, repo: }` of the repo running the action
  RunContext = Struct.new(
    :cfg, :client, :graph, :audit, :notifier, :dry_run, :now, :run_repo,
    keyword_init: true
  ) do
    # @return [Boolean] whether mutations should be skipped
    def dry_run? = dry_run
  end
end
