class PokerTablesController < ApplicationController
  before_action :require_login

  def join
    @table = PokerTable.visible_to(current_user).find(params[:id])
    @table.with_lock do
      @table.join!(current_user)
      @table.start_hand_if_ready!
    end
    redirect_to table_path(@table), notice: "Вы заняли место за столом."
  rescue PokerTable::TableFullError
    redirect_to table_path(@table), alert: "За столом больше нет свободных мест."
  rescue PokerTable::AlreadySeatedError
    redirect_to table_path(@table), notice: "Вы уже сидите за этим столом."
  rescue PokerTable::HandInProgressError
    redirect_to table_path(@table), alert: "Нельзя занять место во время раздачи."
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

    if @table.start_hand_if_ready!
      redirect_to table_path(@table), notice: "Новая раздача началась."
    else
      redirect_to table_path(@table), alert: "Для новой раздачи нужны два игрока со стеком."
    end
  end

  def leave
    @table = PokerTable.visible_to(current_user).find(params[:id])
    returned = @table.with_lock do
      seat = @table.table_seats.active.find_by(user: current_user)
      next unless seat
      hand = @table.poker_hands.active.first
      if hand && hand.state["players"].any? { |p| p["seat_id"] == seat.id }
        result = TexasHoldem.new(table: @table, seats: []).depart(hand.state, seat.id)
        hand.store_result!(result)
      end
      amount = seat.reload.cash_out!
      @table.record!("leave", "#{current_user.name} покинул стол")
      amount
    end
    redirect_to table_path(@table), notice: returned ? "Вы вышли из-за стола. Возвращено #{returned} фишек." : "Вы уже вышли."
  end

  def chat
    table = PokerTable.open.visible_to(current_user).find(params[:id])
    text = params[:body].to_s.strip
    return head :unprocessable_entity unless text.length.in?(1..280)
    table.with_lock do
      return head :forbidden unless table.table_seats.active.exists?(user: current_user)
      table.record!("chat", "#{current_user.name} · #{text}")
    end
    head :no_content
  end
end
