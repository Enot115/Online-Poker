class ClubController < ApplicationController
  before_action :require_login

  def index
    @friends = Friendship.friends(current_user)
    @requests = Friendship.where(recipient: current_user, accepted: false).includes(:sender)
    @invites = TableInvite.where(user: current_user).includes(poker_table: :owner).order(id: :desc)
    @owned = PokerTable.open.where(owner: current_user)
    query = params[:q].to_s.strip.first(60)
    @matches = if query.present?
      ids = Friendship.involving(current_user).pluck(:sender_id, :recipient_id).flatten
      User.where.not(id: ids + [current_user.id]).where("LOWER(name) LIKE LOWER(?) ESCAPE '!'", "%#{User.sanitize_sql_like(query, '!')}%").limit(15)
    else
      []
    end
    render "pages/club"
  end

  def request_friend
    other = User.where.not(id: current_user.id).find(params[:id])
    pair = [current_user.id, other.id].sort.join("-")
    Friendship.create_or_find_by!(pair:) { |f| f.sender = current_user; f.recipient = other }
    redirect_to club_path, notice: "Заявка отправлена."
  end

  def answer
    request = Friendship.where(recipient: current_user, accepted: false).find(params[:id])
    params[:accept] == "yes" ? request.update!(accepted: true) : request.destroy!
    redirect_to club_path
  end

  def create_table
    name = params[:name].to_s.strip
    return redirect_to club_path, alert: "Укажите название до 40 символов." unless name.length.in?(1..40)
    settings = table_options
    table = current_user.with_lock do
      if PokerTable.open.where(owner: current_user).count >= 5
        next nil
      end
      room = PokerTable.create!(settings.merge(owner: current_user, name: name))
      room.record!("create", "Стол открыт")
      room
    end
    return redirect_to club_path, alert: "У вас уже 5 столов. Закройте пустой стол." unless table
    redirect_to table_path(table), notice: "Стол создан. Пригласите друзей и займите место."

  rescue ArgumentError, ActiveRecord::RecordInvalid
    redirect_to club_path, alert: "Проверьте блайнды, время и границы бай-ина."
  end

  def settings
    room = PokerTable.open.where(owner: current_user).find(params[:id])
    room.with_lock do
      raise ArgumentError if room.table_seats.active.exists?
      room.update!(table_options)
      room.record!("settings", "Настройки стола изменены")
    end
    redirect_to table_path(room), notice: "Настройки сохранены."
  rescue ArgumentError, ActiveRecord::RecordInvalid
    redirect_to table_path(room), alert: "Стол должен быть пустым. Проверьте сумму входа и лимиты."
  end

  def rotate
    room = PokerTable.open.where(owner: current_user).find(params[:id])
    room.with_lock { room.increment!(:link_version) }
    redirect_to table_path(room), notice: "Старая ссылка отключена. Уже принятые приглашения сохранены."
  end

  def close
    room = PokerTable.open.where(owner: current_user).find(params[:id])
    room.with_lock do
      if room.table_seats.active.exists?
        return redirect_to club_path, alert: "Закрыть можно только пустой стол."
      end
      room.update!(active: false, link_version: room.link_version + 1)
      room.record!("leave", "Стол закрыт")
    end
    redirect_to club_path
  end

  def invite
    table = PokerTable.open.where(owner: current_user).find(params[:id])
    friend = Friendship.friends(current_user).find(params[:friend_id])
    TableInvite.create_or_find_by!(user: friend, poker_table: table)
    redirect_to table_path(table), notice: "Приглашение доступно в разделе «Друзья»."
  end

  private

  def table_options
    blind = Integer(params.fetch(:blind, 20).to_s, 10)
    places = Integer(params.fetch(:places, 6).to_s, 10)
    seconds = Integer(params.fetch(:turn_seconds, 20).to_s, 10)
    low = Integer((params[:buy_in].presence || blind * 10).to_s, 10)
    high = Integer((params[:max_buy_in].presence || low).to_s, 10)
    raise ArgumentError unless PokerTable::BLINDS.include?(blind) && places.between?(2, 6)
    raise ArgumentError unless low.between?(blind, 1_000_000) && high.between?(low, 1_000_000)
    { small_blind: blind / 2, big_blind: blind, buy_in: low, max_buy_in: high, turn_seconds: seconds, max_players: places }
  end
end
