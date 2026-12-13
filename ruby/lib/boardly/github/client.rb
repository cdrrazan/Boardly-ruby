# frozen_string_literal: true

require "net/http"
require "json"
require "uri"
require "erb"
require_relative "queries"
require_relative "normalize"
require_relative "../model"

module Boardly
  module GitHub
    # Raised on GraphQL `errors`, a non-2xx REST response, or a project that
    # can't be found.
    class ApiError < StandardError; end

    # Thin wrapper over the GitHub GraphQL + REST APIs, using only the stdlib.
    class Client
      API = "https://api.github.com"
      # Sub-issue fields (`subIssuesSummary`, `parent`) live behind a feature flag header.
      SUB_ISSUE_HEADER = { "GraphQL-Features" => "sub_issues" }.freeze

      # @param token [String] GitHub token, sent as a Bearer credential
      def initialize(token)
        @token = token
      end

      # Fetch the whole project (all fields + all items, paged) as a normalized graph.
      #
      # @param owner [String] org or user login
      # @param type [String] "org" or "user"
      # @param number [Integer] project number
      # @return [ProjectGraph]
      # @raise [ApiError] when the project is not found or GraphQL returns errors
      def fetch_project(owner, type, number)
        query = Queries.project_query(type)
        items = []
        cursor = nil
        head = nil

        loop do
          data = graphql(query, { owner: owner, number: number, cursor: cursor }, headers: SUB_ISSUE_HEADER)
          root = type == "org" ? data.dig("organization", "projectV2") : data.dig("user", "projectV2")
          unless root
            raise ApiError, %(Project ##{number} not found for #{type} "#{owner}". Check project.owner/type/number and that the token can read it.)
          end

          head ||= { id: root["id"], title: root["title"], fields: Normalize.fields(root.dig("fields", "nodes")) }
          (root.dig("items", "nodes") || []).each { |n| items << Normalize.item(n) }

          page = root.dig("items", "pageInfo")
          cursor = page && page["hasNextPage"] ? page["endCursor"] : nil
          break unless cursor
        end

        ProjectGraph.new(id: head[:id], title: head[:title], fields: head[:fields], items: items)
      end

      # Set a single-select field on a project item.
      #
      # @param project_id [String] project node ID
      # @param item_id [String] project item ID
      # @param field_id [String] field node ID
      # @param option_id [String] option ID to select
      # @return [Hash] GraphQL `data` payload
      # @raise [ApiError] on GraphQL errors
      def set_single_select(project_id, item_id, field_id, option_id)
        graphql(Queries::SET_SINGLE_SELECT, { projectId: project_id, itemId: item_id, fieldId: field_id, optionId: option_id })
      end

      # Set an iteration field on a project item.
      #
      # @param project_id [String] project node ID
      # @param item_id [String] project item ID
      # @param field_id [String] field node ID
      # @param iteration_id [String] iteration ID
      # @return [Hash] GraphQL `data` payload
      # @raise [ApiError] on GraphQL errors
      def set_iteration(project_id, item_id, field_id, iteration_id)
        graphql(Queries::SET_ITERATION, { projectId: project_id, itemId: item_id, fieldId: field_id, iterationId: iteration_id })
      end

      # Set a number field on a project item.
      #
      # @param project_id [String] project node ID
      # @param item_id [String] project item ID
      # @param field_id [String] field node ID
      # @param value [Numeric] new value
      # @return [Hash] GraphQL `data` payload
      # @raise [ApiError] on GraphQL errors
      def set_number(project_id, item_id, field_id, value)
        graphql(Queries::SET_NUMBER, { projectId: project_id, itemId: item_id, fieldId: field_id, number: value })
      end

      # Move a project item to sit after another item in the default ordering.
      #
      # @param project_id [String] project node ID
      # @param item_id [String] project item ID to move
      # @param after_id [String, nil] item to place it after; nil moves it to the top
      # @return [Hash] GraphQL `data` payload
      # @raise [ApiError] on GraphQL errors
      def set_position(project_id, item_id, after_id)
        graphql(Queries::SET_POSITION, { projectId: project_id, itemId: item_id, afterId: after_id })
      end

      # Ensure a repo label exists, creating it with `color` (6-digit hex, no '#')
      # if missing. An existing label is left untouched (its color is not changed).
      #
      # @param owner [String] repository owner
      # @param repo [String] repository name
      # @param name [String] label name
      # @param color [String] 6-digit hex, no '#'
      # @return [Hash, nil] the created label, or nil when it already existed
      # @raise [ApiError] on any failure other than 422 (already exists)
      def ensure_label(owner, repo, name, color)
        rest(:post, "/repos/#{owner}/#{repo}/labels", { name: name, color: color })
      rescue ApiError => e
        # 422 = label already exists; anything else is a real failure.
        raise unless e.message.include?("-> 422")
      end

      # Add labels to an issue/PR. Additive — labels already on the item are kept.
      #
      # @param owner [String] repository owner
      # @param repo [String] repository name
      # @param issue_number [Integer] issue or PR number
      # @param labels [Array<String>] label names to add
      # @return [Array<Hash>] all labels now on the issue
      # @raise [ApiError] on a non-2xx response
      def add_labels(owner, repo, issue_number, labels)
        rest(:post, "/repos/#{owner}/#{repo}/issues/#{issue_number}/labels", { labels: labels })
      end

      # Remove a single label from an issue/PR by exact name.
      #
      # @param owner [String] repository owner
      # @param repo [String] repository name
      # @param issue_number [Integer] issue or PR number
      # @param name [String] label name
      # @return [Array<Hash>] labels remaining on the issue
      # @raise [ApiError] on a non-2xx response, including 404 when the label isn't applied
      def remove_label(owner, repo, issue_number, name)
        rest(:delete, "/repos/#{owner}/#{repo}/issues/#{issue_number}/labels/#{ERB::Util.url_encode(name)}")
      end

      # Assign users to an issue/PR. Additive — existing assignees are kept.
      # GitHub silently ignores logins that can't be assigned (non-collaborators).
      #
      # @param owner [String] repository owner
      # @param repo [String] repository name
      # @param issue_number [Integer] issue or PR number
      # @param assignees [Array<String>] logins to assign
      # @return [Hash] the updated issue
      # @raise [ApiError] on a non-2xx response
      def add_assignees(owner, repo, issue_number, assignees)
        rest(:post, "/repos/#{owner}/#{repo}/issues/#{issue_number}/assignees", { assignees: assignees })
      end

      # Post a comment on an issue/PR.
      #
      # @param owner [String] repository owner
      # @param repo [String] repository name
      # @param issue_number [Integer] issue or PR number
      # @param body [String] Markdown comment body
      # @return [Hash] the created comment
      # @raise [ApiError] on a non-2xx response
      def comment(owner, repo, issue_number, body)
        rest(:post, "/repos/#{owner}/#{repo}/issues/#{issue_number}/comments", { body: body })
      end

      # Returns [{ body:, created_at: }, ...] for de-duplicating nudges.
      # Only the first page (up to 100 comments) is fetched.
      #
      # @param owner [String] repository owner
      # @param repo [String] repository name
      # @param issue_number [Integer] issue or PR number
      # @return [Array<Hash{Symbol => String}>]
      # @raise [ApiError] on a non-2xx response
      def list_comments(owner, repo, issue_number)
        rest(:get, "/repos/#{owner}/#{repo}/issues/#{issue_number}/comments?per_page=100")
          .map { |c| { body: c["body"].to_s, created_at: c["created_at"] } }
      end

      # Open a new issue.
      #
      # @param owner [String] repository owner
      # @param repo [String] repository name
      # @param title [String] issue title
      # @param body [String] Markdown issue body
      # @param labels [Array<String>] label names to apply
      # @return [Integer] the new issue's number
      # @raise [ApiError] on a non-2xx response
      def create_issue(owner, repo, title, body, labels)
        rest(:post, "/repos/#{owner}/#{repo}/issues", { title: title, body: body, labels: labels })["number"]
      end

      private

      def graphql(query, variables, headers: {})
        resp = post_json("#{API}/graphql", { query: query, variables: variables }, headers)
        body = JSON.parse(resp.body)
        if body["errors"]
          raise ApiError, "GraphQL error: #{body["errors"].map { |e| e["message"] }.join("; ")}"
        end

        body["data"]
      end

      def rest(method, path, payload = nil)
        uri = URI("#{API}#{path}")
        resp =
          case method
          when :get then request(Net::HTTP::Get.new(uri))
          when :delete then request(Net::HTTP::Delete.new(uri))
          else post_json(uri.to_s, payload, {})
          end
        raise ApiError, "REST #{method.upcase} #{path} -> #{resp.code}: #{resp.body}" unless resp.is_a?(Net::HTTPSuccess)

        resp.body.empty? ? {} : JSON.parse(resp.body)
      end

      def post_json(url, payload, headers)
        req = Net::HTTP::Post.new(URI(url))
        req.body = JSON.generate(payload)
        req["Content-Type"] = "application/json"
        headers.each { |k, v| req[k] = v }
        request(req)
      end

      def request(req)
        uri = req.uri
        req["Authorization"] = "Bearer #{@token}"
        req["Accept"] = "application/vnd.github+json"
        req["User-Agent"] = "boardly-ruby"
        Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(req) }
      end
    end
  end
end
