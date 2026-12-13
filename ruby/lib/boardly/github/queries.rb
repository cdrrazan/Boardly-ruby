# frozen_string_literal: true

module Boardly
  module GitHub
    # GraphQL documents for reading and mutating Projects (v2).
    module Queries
      # A requested reviewer is either a User (login) or a Team (org/slug).
      REVIEWER_FIELDS = <<~GQL
        __typename
        ... on User { login }
        ... on Team { slug organization { login } }
      GQL

      # Selection set for one project item: its field values plus the Issue or
      # PullRequest behind it (including pending reviewers).
      ITEM_FIELDS = <<~GQL
        id
        updatedAt
        fieldValues(first: 30) {
          nodes {
            __typename
            ... on ProjectV2ItemFieldSingleSelectValue { name optionId updatedAt field { ... on ProjectV2FieldCommon { name } } }
            ... on ProjectV2ItemFieldIterationValue { title iterationId updatedAt field { ... on ProjectV2FieldCommon { name } } }
            ... on ProjectV2ItemFieldNumberValue { number updatedAt field { ... on ProjectV2FieldCommon { name } } }
            ... on ProjectV2ItemFieldTextValue { text updatedAt field { ... on ProjectV2FieldCommon { name } } }
            ... on ProjectV2ItemFieldDateValue { date updatedAt field { ... on ProjectV2FieldCommon { name } } }
          }
        }
        content {
          __typename
          ... on Issue {
            id number title url state closedAt updatedAt
            repository { owner { login } name }
            assignees(first: 20) { nodes { login } }
            labels(first: 30) { nodes { name } }
            subIssuesSummary { total completed percentCompleted }
            parent { number title url }
            closedByPullRequestsReferences(first: 5, includeClosedPrs: false) {
              nodes { reviewRequests(first: 20) { nodes { requestedReviewer { #{REVIEWER_FIELDS} } } } }
            }
          }
          ... on PullRequest {
            id number title url state merged closedAt updatedAt
            repository { owner { login } name }
            assignees(first: 20) { nodes { login } }
            labels(first: 30) { nodes { name } }
            reviewRequests(first: 20) { nodes { requestedReviewer { #{REVIEWER_FIELDS} } } }
          }
        }
      GQL

      # Build the paged project query. Fetches up to 50 fields and 100 items per
      # page; pass the previous page's `endCursor` as `$cursor` for the next.
      #
      # @param owner_type [String] "org" for an organization; anything else queries a user
      # @return [String] GraphQL query taking `$owner`, `$number` and `$cursor`
      def self.project_query(owner_type)
        root = (owner_type == "org") ? "organization" : "user"
        <<~GQL
          query($owner: String!, $number: Int!, $cursor: String) {
            #{root}(login: $owner) {
              projectV2(number: $number) {
                id
                title
                fields(first: 50) {
                  nodes {
                    __typename
                    ... on ProjectV2FieldCommon { id name dataType }
                    ... on ProjectV2SingleSelectField { id name dataType options { id name } }
                    ... on ProjectV2IterationField {
                      id name dataType
                      configuration {
                        iterations { id title startDate duration }
                        completedIterations { id title startDate duration }
                      }
                    }
                  }
                }
                items(first: 100, after: $cursor) {
                  pageInfo { hasNextPage endCursor }
                  nodes { #{ITEM_FIELDS} }
                }
              }
            }
          }
        GQL
      end

      # Set a single-select field value on an item.
      SET_SINGLE_SELECT = <<~GQL
        mutation($projectId: ID!, $itemId: ID!, $fieldId: ID!, $optionId: String!) {
          updateProjectV2ItemFieldValue(input: { projectId: $projectId, itemId: $itemId, fieldId: $fieldId, value: { singleSelectOptionId: $optionId } }) { projectV2Item { id } }
        }
      GQL

      # Set an iteration field value on an item.
      SET_ITERATION = <<~GQL
        mutation($projectId: ID!, $itemId: ID!, $fieldId: ID!, $iterationId: String!) {
          updateProjectV2ItemFieldValue(input: { projectId: $projectId, itemId: $itemId, fieldId: $fieldId, value: { iterationId: $iterationId } }) { projectV2Item { id } }
        }
      GQL

      # Set a number field value on an item.
      SET_NUMBER = <<~GQL
        mutation($projectId: ID!, $itemId: ID!, $fieldId: ID!, $number: Float!) {
          updateProjectV2ItemFieldValue(input: { projectId: $projectId, itemId: $itemId, fieldId: $fieldId, value: { number: $number } }) { projectV2Item { id } }
        }
      GQL

      # Move an item after `$afterId` (null moves it to the top).
      SET_POSITION = <<~GQL
        mutation($projectId: ID!, $itemId: ID!, $afterId: ID) {
          updateProjectV2ItemPosition(input: { projectId: $projectId, itemId: $itemId, afterId: $afterId }) { clientMutationId }
        }
      GQL
    end
  end
end
