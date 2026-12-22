class PagesController < ApplicationController
  def table
    TableSeat.release_expired!
    @table = PokerTable.visible_to(current_user).find(params[:id])
    # Recover overdue turns after a restart of the in-process job queue.
    active_hand = @table.poker_hands.active.first
    active_hand.expire_turn! if active_hand&.turn_expired?
    @events = @table.table_events.order(id: :desc).limit(80).to_a.reverse
    @friends = Friendship.friends(current_user) if current_user && @table.owner_id == current_user.id
    @seats = @table.table_seats.active.includes(:user).order(:created_at)
    @current_seat = @seats.find { |seat| seat.user_id == current_user&.id }
    @occupied = current_user.table_seats.active.includes(:poker_table).first if current_user && !@current_seat
    @hand = @table.poker_hands.active.first || @table.poker_hands.order(id: :desc).first
    @hand = nil if @hand&.state&.dig("cancelled")
  end

  def earn
    @tasks = DailyChallenge.tasks(current_user)

    week_start = Date.current.beginning_of_week
    week_dates = 7.times.map { |offset| week_start + offset.days }
    completed_dates = if logged_in?
      current_user.challenge_completions
        .joins(:daily_challenge)
        .where(daily_challenges: { active_on: week_dates })
        .distinct.pluck("daily_challenges.active_on")
    else
      []
    end

    weekday_labels = %w[ВС ПН ВТ СР ЧТ ПТ СБ]
    @challenge_week = week_dates.map do |date|
      {
        date:,
        label: weekday_labels[date.wday],
        completed: completed_dates.include?(date),
        current: date == Date.current
      }
    end
  end

  def profile
    @table_visit_count = 0
    @completion_count = 0
    @earned_chips = 0
    @activity = []
    @active_seat = nil

    return unless logged_in?

    table_seats = current_user.table_seats.includes(:poker_table).order(created_at: :desc)
    @table_visit_count = table_seats.count
    @active_seat = table_seats.active.first
    completions = current_user.challenge_completions
    @completion_count = completions.count
    @earned_chips = completions.sum(:reward_chips)
    recent = completions.includes(:daily_challenge).order(created_at: :desc).limit(8)
    @activity = (table_seats.limit(8).to_a + recent.to_a).sort_by(&:created_at).reverse.first(8)
  end
end
