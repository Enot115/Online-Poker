class PokerTablesController < ApplicationController
  before_action :require_login

  def join
    TableSeat.release_expired!
    @table = PokerTable.visible_to(current_user).find(params[:id])
    @table.with_lock do
      amount = params[:amount].to_s
      raise PokerTable::InvalidBuyIn unless amount.empty? || amount.match?(/\A[1-9][0-9]{0,9}\z/)
      @table.join!(current_user, amount: amount.empty? ? nil : amount.to_i)
      @table.start_hand_if_ready!
    end
    redirect_to table_path(@table), notice: "Вы заняли место за столом."
  rescue PokerTable::InvalidBuyIn
    redirect_to table_path(@table), alert: "Укажите бай-ин в пределах лимитов стола."
  rescue PokerTable::TableFullError
    redirect_to table_path(@table), alert: "За столом больше нет свободных мест."
  rescue PokerTable::AlreadySeatedError, ActiveRecord::RecordNotUnique
    occupied = TableSeat.active.find_by(user_id: current_user.id)
    raise unless occupied
    redirect_to table_path(occupied.poker_table_id), alert: "У вас уже есть место за столом «#{occupied.poker_table.name}». Чтобы сменить стол, сначала покиньте его."
  rescue User::InsufficientChipsError
    redirect_to table_path(@table), alert: "Не хватает фишек для входа за этот стол."
  end

  def action
    @table = PokerTable.visible_to(current_user).find(params[:id])
    hand = @table.poker_hands.active.first || raise(PokerHand::HandInProgressError)
    hand.act!(user: current_user, action: params[:move], raise_to: params[:raise_to], revision: params[:revision])
    redirect_to table_path(@table)
  rescue PokerHand::HandInProgressError
    redirect_to table_path(@table), alert: "Состояние стола изменилось."
  rescue TexasHoldem::InvalidAction => error
    redirect_to table_path(@table), alert: error.message
  end

  def next_hand
    @table = PokerTable.visible_to(current_user).find(params[:id])
    raise ActiveRecord::RecordNotFound unless @table.table_seats.active.exists?(user: current_user)

    if params[:previous_id].present?
      TableSeat.release_expired!
      PokerHand.start_next!(@table, previous_id: params[:previous_id], user: current_user, seat_id: params[:seat_id])
      return head :no_content
    end

    if @table.start_hand_if_ready!
      redirect_to table_path(@table), notice: "Новая раздача началась."
    else
      redirect_to table_path(@table), alert: "Для новой раздачи нужны два игрока со стеком."
    end
  end

  def rebuy
    table = PokerTable.open.visible_to(current_user).find(params[:id])
    seat = table.table_seats.active.find_by(user_id: current_user.id, id: params[:seat_id].to_s)
    raise TableSeat::RebuyError, "Сначала займите место за столом." unless seat
    raw = params[:amount].to_s.strip
    raise TableSeat::RebuyError, "Введите целое число фишек больше нуля." unless raw.match?(/\A[1-9][0-9]{0,9}\z/)
    status = seat.rebuy!(raw.to_i, version: params[:rebuy_version].to_s)
    table.start_hand_if_ready! if status == :applied && !table.poker_hands.exists?
    message = status == :queued ? "С баланса списано #{raw} фишек. Они добавятся в стек после раздачи." : "В стек добавлено #{raw} фишек."
    redirect_to table_path(table), status: :see_other, notice: message
  rescue TableSeat::RebuyError => error
    redirect_to table_path(table), status: :see_other, alert: error.message
  rescue User::InsufficientChipsError
    redirect_to table_path(table), status: :see_other, alert: "Не хватает фишек на балансе. Уменьшите сумму или решите задачу."
  end

  def resume
    table = PokerTable.open.visible_to(current_user).find(params[:id])
    table.with_lock do
      seat = table.table_seats.active.find_by!(user: current_user, id: params[:seat_id])
      if seat.away?
        seat.update!(missed_turns: 0, seen_at: Time.current)
        table.record!("join", "#{current_user.name} вернулся в игру")
        table.start_hand_if_ready! unless table.poker_hands.exists?
      end
    end
    redirect_to table_path(table), status: :see_other
  end

  def heartbeat
    count = current_user.table_seats.active.where(poker_table_id: params[:id], id: params[:seat_id])
      .where("seen_at >= ?", TableSeat::GRACE.ago).update_all(seen_at: Time.current)
    head(count == 1 ? :no_content : :conflict)
  end

  def leave
    @table = PokerTable.visible_to(current_user).find(params[:id])
    seats = @table.table_seats.active.where(user_id: current_user.id)
    seats = seats.where(id: params[:seat_id]) if params[:seat_id].present?
    id = seats.pick(:id)
    returned = @table.release_seat!(id) if id
    destination = params[:lobby] == "1" ? root_path : table_path(@table)
    redirect_to destination, status: :see_other, notice: returned ? "Вы вышли из-за стола. Возвращено #{returned} фишек." : "Вы уже вышли."
  end

  def chat
    table = PokerTable.open.visible_to(current_user).find(params[:id])
    text = params[:body].to_s.strip
    return head :unprocessable_entity unless text.length.in?(1..280)
    table.with_lock do
      seat = table.table_seats.active.find_by(user: current_user)
      return head :forbidden unless seat
      kind = "chat"
      if TableEvent::REACTIONS.include?(text)
        kind = "reaction:#{seat.id}"
        return head :too_many_requests if table.table_events.where(kind: kind, created_at: 2.seconds.ago..).exists?
      end
      table.record!(kind, "#{current_user.name} · #{text}")
    end
    head :no_content
  end
end
