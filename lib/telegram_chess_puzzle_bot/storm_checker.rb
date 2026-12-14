# frozen_string_literal: true

module TelegramChessPuzzleBot
  class StormChecker
    DATE_FORMAT = '%Y/%-m/%-d'
    # One participant may use more than one Lichess account. Their best
    # completed Storm score is used for the day's table and awards.
    ACCOUNT_ALIASES = { 'gregovskis' => 'GregoryZavalny' }.freeze

    Result = Struct.new(:username, :done, :day, :error, keyword_init: true)

    def initialize(lichess_client:, today: Date.today)
      @lichess_client = lichess_client
      @today = today
    end

    def check(usernames)
      merge_account_results(usernames.map { |username| check_one(username) })
    end

    private

    def merge_account_results(results)
      canonical_usernames = results.map { |result| canonical_username(result.username) }.uniq
      canonical_usernames.map do |username|
        accounts = results.select { |result| canonical_username(result.username) == username }
        completed = accounts.select(&:done)
        if completed.any?
          best = completed.max_by { |result| result.day.fetch('score', 0).to_i }
          Result.new(username: username, done: true, day: best.day)
        elsif (available = accounts.find { |result| result.error.nil? })
          Result.new(username: username, done: false, day: available.day)
        else
          Result.new(username: username, done: false, error: accounts.first.error)
        end
      end
    end

    def canonical_username(username)
      ACCOUNT_ALIASES.find { |alias_name, _| alias_name.casecmp?(username.to_s) }&.last || username
    end

    def check_one(username)
      dashboard = @lichess_client.fetch_storm_dashboard(username, days: 1)
      today_key = @today.strftime(DATE_FORMAT)
      day = dashboard.fetch('days', []).find { |row| row['_id'] == today_key }
      Result.new(username: username, done: !!day && day.fetch('runs', 0).to_i.positive?, day: day)
    rescue StandardError => e
      Result.new(username: username, done: false, error: e)
    end
  end
end
