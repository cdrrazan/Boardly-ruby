# frozen_string_literal: true

module Boardly
  module Util
    # Accessors that map configured field NAMES to values on an item, plus small
    # field lookups. Mirrors the TS `util/project.ts`.
    #
    # All name matching is case-insensitive, so config can say `status` for a
    # project field called `Status`.
    module Project
      module_function

      # Look up a project field by name (case-insensitive).
      # @param graph [Boardly::ProjectGraph] the fetched project
      # @param name [String, Symbol, nil] the field name
      # @return [Boardly::ProjectField, nil] the field, or nil if `name` is nil or unknown
      def find_field(graph, name)
        return nil if name.nil?

        lower = name.to_s.downcase
        graph.fields.find { |f| f.name.to_s.downcase == lower }
      end

      # Look up a project field that a feature cannot run without.
      # @param graph [Boardly::ProjectGraph] the fetched project
      # @param name [String, Symbol, nil] the field name
      # @param purpose [String] what the field is needed for, used in the error message
      # @return [Boardly::ProjectField] the field
      # @raise [Boardly::ConfigError] when the field does not exist; lists the available fields
      def require_field(graph, name, purpose)
        field = find_field(graph, name)
        return field if field

        available = graph.fields.map(&:name).join(", ")
        raise Boardly::ConfigError, %(Field "#{name}" (needed for #{purpose}) not found on project. Available fields: #{available})
      end

      # An item's value for a field, by field name (case-insensitive).
      # @param item [Boardly::ProjectItem] the project item
      # @param field_name [String, Symbol, nil] the field name
      # @return [Boardly::FieldValue, nil] the value, or nil if the item has none for that field
      def value_for(item, field_name)
        lower = field_name.to_s.downcase
        item.field_values.find { |v| v.field_name.to_s.downcase == lower }
      end

      # The item's status option name, using the configured status field.
      # @param item [Boardly::ProjectItem] the project item
      # @param cfg [Boardly::Config] config; reads `fields[:status]`
      # @return [String, nil] the selected status, or nil if unset
      def status_of(item, cfg) = value_for(item, cfg.fields[:status])&.single_select&.name

      # When the item's status value was last changed.
      # @param item [Boardly::ProjectItem] the project item
      # @param cfg [Boardly::Config] config; reads `fields[:status]`
      # @return [String, nil] ISO 8601 timestamp, or nil if the status is unset
      def status_updated_at(item, cfg) = value_for(item, cfg.fields[:status])&.updated_at

      # The item's priority option name, using the configured priority field.
      # @param item [Boardly::ProjectItem] the project item
      # @param cfg [Boardly::Config] config; reads `fields[:priority]`
      # @return [String, nil] the selected priority, or nil if unset
      def priority_of(item, cfg) = value_for(item, cfg.fields[:priority])&.single_select&.name

      # The item's iteration, using the configured iteration field.
      # @param item [Boardly::ProjectItem] the project item
      # @param cfg [Boardly::Config] config; reads `fields[:iteration]`
      # @return [Boardly::IterationValue, nil] the assigned iteration, or nil if unset
      def iteration_of(item, cfg) = value_for(item, cfg.fields[:iteration])&.iteration

      # The item's numeric estimate, if an estimate field is configured.
      # @param item [Boardly::ProjectItem] the project item
      # @param cfg [Boardly::Config] config; reads `fields[:estimate]`
      # @return [Numeric, nil] the estimate, or nil if unconfigured or unset
      def estimate_of(item, cfg)
        return nil unless cfg.fields[:estimate]

        value_for(item, cfg.fields[:estimate])&.number
      end

      # Whether the item's status is one of the configured done statuses
      # (case-insensitive).
      # @param item [Boardly::ProjectItem] the project item
      # @param cfg [Boardly::Config] config; reads `fields[:status]` and `done_statuses`
      # @return [Boolean] false when the item has no status
      def done?(item, cfg)
        status = status_of(item, cfg)
        return false unless status

        cfg.done_statuses.any? { |d| d.downcase == status.downcase }
      end

      # The option ID for a single-select option, by name (case-insensitive).
      # Mutations need the ID, while config refers to options by name.
      # @param field [Boardly::ProjectField] a single-select field
      # @param name [String, Symbol] the option name
      # @return [String, nil] the option ID, or nil if no option matches
      def option_id(field, name)
        lower = name.to_s.downcase
        opt = (field.options || []).find { |o| o[:name].to_s.downcase == lower }
        opt && opt[:id]
      end
    end
  end
end
