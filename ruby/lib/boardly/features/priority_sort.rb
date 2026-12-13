# frozen_string_literal: true

require_relative "../util/project"

module Boardly
  module Features
    # Priority auto-sort: reorder items so higher-priority cards float to the top.
    # Note: manual order only shows on board views whose sort is set to "manual".
    #
    # Driven by `features.priority_sort` (`prioritySort`): `order` lists the
    # priority values highest first, matched case-insensitively against the
    # configured `priority` field.
    module PrioritySort
      module_function

      # Reorder the project's items by priority rank.
      #
      # Does nothing when the items are already in order. Otherwise records a
      # single audit entry and, unless dry-run, repositions every item in turn.
      #
      # @param ctx [Boardly::RunContext] the shared run context
      # @return [void]
      # @raise [Boardly::ConfigError] if the configured priority field is missing
      # @raise [Boardly::GitHub::ApiError] if repositioning an item fails
      def run(ctx)
        cfg = ctx.cfg
        graph = ctx.graph
        feature = cfg.features[:priority_sort]
        return unless feature

        Util::Project.require_field(graph, cfg.fields[:priority], "priority sort")
        order = feature[:order].map(&:downcase)

        rank = lambda do |item|
          p = Util::Project.priority_of(item, cfg)&.downcase
          idx = p ? order.index(p) : nil
          idx.nil? ? order.length : idx # unknown / unset -> bottom
        end

        current = graph.items
        # Stable sort by rank; ties keep current relative order.
        desired = current.each_with_index.sort_by { |item, index| [rank.call(item), index] }.map(&:first)

        if current.map(&:id) == desired.map(&:id)
          puts "priority-sort: items already ordered by priority."
          return
        end

        ctx.audit.record("priority-sort", "reorder", graph.title, "reordered #{desired.length} items by priority")
        return if ctx.dry_run

        after_id = nil
        desired.each do |item|
          ctx.client.set_position(graph.id, item.id, after_id)
          after_id = item.id
        end
      end
    end
  end
end
