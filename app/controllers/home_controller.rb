class HomeController < ApplicationController
  def show
    @tables = PokerTable.open.visible_to(current_user).order(:id)
    @seat_counts = TableSeat.active.group(:poker_table_id).count
    @current_table_ids = logged_in? ? current_user.table_seats.active.pluck(:poker_table_id) : []
    @tasks = DailyChallenge.tasks
    @done = logged_in? ? current_user.challenge_completions.where(daily_challenge: @tasks).count : 0
    @table_visit_count = logged_in? ? current_user.table_seats.count : 0
    @leaderboard = User.order(chip_balance: :desc, id: :asc).limit(10)
  end
end
