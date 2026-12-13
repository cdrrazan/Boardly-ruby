# frozen_string_literal: true

require_relative "../model"

module Boardly
  module GitHub
    # Pure translators from raw Projects (v2) GraphQL JSON (String-keyed hashes)
    # into the normalized domain model. Kept free of I/O so they're unit-testable.
    module Normalize
      module_function

      # Normalize the project's field nodes, skipping empty union members.
      #
      # @param nodes [Array<Hash>, nil] `fields.nodes` from the project query
      # @return [Array<ProjectField>]
      def fields(nodes)
        (nodes || []).select { |n| n && n["id"] }.map do |n|
          field = ProjectField.new(id: n["id"], name: n["name"], data_type: n["dataType"] || "OTHER")
          field.options = n["options"].map { |o| { id: o["id"], name: o["name"] } } if n["options"]
          if (cfg = n["configuration"])
            field.iterations = (cfg["iterations"] || []).map { |i| map_iteration(i) }
            # GitHub returns completed iterations oldest-first; expose most-recent-first.
            field.completed_iterations = (cfg["completedIterations"] || []).map { |i| map_iteration(i) }.reverse
          end
          field
        end
      end

      # Normalize one project item. Field values of unsupported types are dropped,
      # and content is nil unless it is an Issue or PullRequest.
      #
      # @param node [Hash] one `items.nodes` entry
      # @return [ProjectItem]
      def item(node)
        field_values = []
        (node.dig("fieldValues", "nodes") || []).each do |fv|
          name = fv.dig("field", "name")
          next unless name

          base = FieldValue.new(field_name: name, updated_at: fv["updatedAt"])
          case fv["__typename"]
          when "ProjectV2ItemFieldSingleSelectValue"
            base.single_select = SingleSelectValue.new(name: fv["name"], option_id: fv["optionId"])
          when "ProjectV2ItemFieldIterationValue"
            base.iteration = IterationValue.new(title: fv["title"], iteration_id: fv["iterationId"])
          when "ProjectV2ItemFieldNumberValue" then base.number = fv["number"]
          when "ProjectV2ItemFieldTextValue" then base.text = fv["text"]
          when "ProjectV2ItemFieldDateValue" then base.date = fv["date"]
          else next
          end
          field_values << base
        end

        content = nil
        c = node["content"]
        if c && %w[Issue PullRequest].include?(c["__typename"])
          content = IssueContent.new(
            type: c["__typename"], node_id: c["id"], number: c["number"], title: c["title"],
            url: c["url"], state: c["state"], merged: c["merged"], closed_at: c["closedAt"],
            updated_at: c["updatedAt"], repo_owner: c.dig("repository", "owner", "login"),
            repo_name: c.dig("repository", "name"),
            assignees: (c.dig("assignees", "nodes") || []).map { |a| a["login"] },
            labels: (c.dig("labels", "nodes") || []).map { |l| l["name"] },
            reviewers: reviewers(c),
            sub_issues: sub_issues(c["subIssuesSummary"]),
            parent: c["parent"] && ParentRef.new(number: c["parent"]["number"], title: c["parent"]["title"], url: c["parent"]["url"])
          )
        end

        ProjectItem.new(id: node["id"], updated_at: node["updatedAt"], field_values: field_values, content: content)
      end

      # @param i [Hash] raw iteration node
      # @return [IterationInfo]
      def map_iteration(i)
        IterationInfo.new(id: i["id"], title: i["title"], start_date: i["startDate"], duration: i["duration"])
      end

      # @param s [Hash, nil] raw `subIssuesSummary`
      # @return [SubIssues, nil] nil when GitHub returned no summary
      def sub_issues(s)
        return nil unless s

        SubIssues.new(total: s["total"], completed: s["completed"], percent_completed: s["percentCompleted"])
      end

      # Pending requested reviewers for a content node: the PR's own
      # reviewRequests, or (for an issue) those of the PRs that close it.
      # Deduplicated; empty once every requested reviewer has reviewed.
      #
      # @param c [Hash] raw Issue or PullRequest content node
      # @return [Array<String>] logins and org/team slugs
      def reviewers(c)
        request_nodes =
          if c["__typename"] == "PullRequest"
            c.dig("reviewRequests", "nodes") || []
          else
            (c.dig("closedByPullRequestsReferences", "nodes") || [])
              .flat_map { |pr| pr.dig("reviewRequests", "nodes") || [] }
          end
        request_nodes.filter_map { |n| reviewer_handle(n["requestedReviewer"]) }.uniq
      end

      # A requestedReviewer union node -> a mentionable handle, or nil.
      #
      # @param r [Hash, nil] raw requestedReviewer node
      # @return [String, nil] a User's login, a Team's "org/slug", or nil for other types
      def reviewer_handle(r)
        return nil unless r

        case r["__typename"]
        when "User" then r["login"]
        when "Team" then r["slug"] && "#{r.dig('organization', 'login')}/#{r['slug']}".sub(%r{\A/}, "")
        end
      end
    end
  end
end
