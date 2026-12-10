# frozen_string_literal: true

require 'date'
require 'fileutils'
require 'json'

module TelegramChessPuzzleBot
  class StormCupTracker
    DEFAULT_PATH = File.expand_path('../../tmp/storm_cups.json', __dir__)

    def initialize(path: DEFAULT_PATH)
      @path = path
    end

    # Kept under its original name because the reminder and bot already call it.
    # It now persists all daily awards: first, second and no-run marks.
    def record_daily_winners(date:, results:)
      awards = daily_awards(results)
      state = load
      state['days'] ||= {}
      state['days'][date.iso8601] = {
        'score' => awards.fetch(:score),
        'winners' => awards.fetch(:winners),
        'seconds' => awards.fetch(:seconds),
        'missed' => awards.fetch(:missed)
      }
      save(state)
      awards.fetch(:winners)
    end

    def current_winner_names(results)
      daily_awards(results).fetch(:winners).map { |username| StormReport.display_name_for(username) }
    end

    def current_second_names(results)
      daily_awards(results).fetch(:seconds).map { |username| StormReport.display_name_for(username) }
    end

    def weekly_counts(date: Date.today)
      weekly_awards(date: date).each_with_object(Hash.new(0)) do |(username, awards), counts|
        cups = awards.fetch('cups')
        counts[username] = cups if cups.positive?
      end
    end

    def weekly_awards(date: Date.today)
      state = load
      days = state.fetch('days', {})
      week_dates(date).each_with_object(Hash.new { |hash, key| hash[key] = blank_awards }) do |day, totals|
        entry = days[day.iso8601]
        next unless entry

        Array(entry['winners']).each { |username| totals[username]['cups'] += 1 }
        Array(entry['seconds']).each { |username| totals[username]['silvers'] += 1 }
        Array(entry['missed']).each { |username| totals[username]['poops'] += 1 }
      end
    end

    def weekly_report(date: Date.today)
      awards = weekly_awards(date: date)
      return '🏆🥈💩 Puzzle Storm за неделю: пока нет записей.' if awards.empty?

      lines = ['🏆🥈💩 **Puzzle Storm за неделю:**']
      awards.sort_by do |username, totals|
        [-totals.fetch('cups'), -totals.fetch('silvers'), totals.fetch('poops'), StormReport.display_name_for(username)]
      end.each do |username, totals|
        lines << "#{StormReport.escape(StormReport.display_name_for(username))} — 🏆 #{totals.fetch('cups')} · 🥈 #{totals.fetch('silvers')} · 💩 #{totals.fetch('poops')}"
      end
      lines.join("\n")
    end

    private

    def daily_awards(results)
      done = results.select(&:done)
      scores = done.map { |result| result.day.fetch('score', 0).to_i }
      top_score = scores.max
      winners = top_score ? done.select { |result| score_for(result) == top_score } : []
      second_score = scores.uniq.sort.reverse[1]
      seconds = second_score ? done.select { |result| score_for(result) == second_score } : []
      missed = results.reject { |result| result.done || result.error }

      {
        score: top_score || 0,
        winners: sorted_usernames(winners),
        seconds: sorted_usernames(seconds),
        missed: missed.map(&:username).sort_by { |username| StormReport.display_name_for(username) }
      }
    end

    def score_for(result)
      result.day.fetch('score', 0).to_i
    end

    def sorted_usernames(results)
      results.map(&:username).sort_by { |username| StormReport.display_name_for(username) }
    end

    def blank_awards
      { 'cups' => 0, 'silvers' => 0, 'poops' => 0 }
    end

    def week_dates(date)
      start = date - (date.cwday - 1)
      (0..6).map { |offset| start + offset }
    end

    def load
      return {} unless File.exist?(@path)

      JSON.parse(File.read(@path))
    rescue JSON::ParserError
      {}
    end

    def save(state)
      FileUtils.mkdir_p(File.dirname(@path))
      tmp_path = "#{@path}.tmp"
      File.write(tmp_path, JSON.pretty_generate(state))
      File.rename(tmp_path, @path)
    end
  end
end
