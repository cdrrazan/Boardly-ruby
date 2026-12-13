# frozen_string_literal: true

require "time"
require "date"

module Boardly
  module Util
    # Small, dependency-free date/time helpers (mirrors the TS `dates.ts`).
    module Dates
      # Seconds per day, despite the name: the name is kept from the TS port
      # (where dates are milliseconds), but Ruby Time arithmetic is in seconds.
      MS_PER_DAY = 24 * 60 * 60

      module_function

      # Coerce a value to a Time.
      # @param value [Time, String, #to_s] a Time, or an ISO 8601 timestamp
      # @return [Time] the value itself if already a Time, else the parsed time
      # @raise [ArgumentError] when the string is not valid ISO 8601
      def parse(value) = value.is_a?(Time) ? value : Time.iso8601(value.to_s)

      # Fractional days from `from` to `to` (negative if `to` precedes `from`).
      # @param from [Time, String] start time (Time or ISO 8601)
      # @param to [Time, String] end time (Time or ISO 8601)
      # @return [Float] elapsed days
      # @raise [ArgumentError] when either string is not valid ISO 8601
      def days_between(from, to) = (parse(to) - parse(from)) / MS_PER_DAY.to_f

      # Fractional hours from `from` to `to` (negative if `to` precedes `from`).
      # @param from [Time, String] start time (Time or ISO 8601)
      # @param to [Time, String] end time (Time or ISO 8601)
      # @return [Float] elapsed hours
      # @raise [ArgumentError] when either string is not valid ISO 8601
      def hours_between(from, to) = (parse(to) - parse(from)) / 3600.0

      # End time (exclusive) of an iteration given its start date and duration in days.
      # The start is taken as midnight UTC, matching the TS edition.
      # @param start_date [String] iteration start date, `YYYY-MM-DD`
      # @param duration_days [Integer] iteration length in days
      # @return [Time] the instant the iteration ends (UTC)
      # @raise [ArgumentError] when `start_date` is not a valid date
      def iteration_end(start_date, duration_days)
        start = Time.iso8601("#{start_date}T00:00:00Z")
        start + (duration_days * MS_PER_DAY)
      end

      # Whether an iteration is over at `now`.
      # @param start_date [String] iteration start date, `YYYY-MM-DD`
      # @param duration_days [Integer] iteration length in days
      # @param now [Time] the reference time
      # @return [Boolean] true once `now` reaches the (exclusive) end time
      # @raise [ArgumentError] when `start_date` is not a valid date
      def iteration_has_ended?(start_date, duration_days, now)
        now >= iteration_end(start_date, duration_days)
      end
    end
  end
end
