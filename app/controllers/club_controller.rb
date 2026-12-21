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
    blind = params[:blind].to_i.in?([10, 20, 50, 100]) ? params[:blind].to_i : 20
    table = current_user.with_lock do
      if PokerTable.open.where(owner: current_user).count >= 5
        next nil
      end
      room = PokerTable.create!(owner: current_user, name:, small_blind: blind / 2,
        big_blind: blind, buy_in: blind * 10, max_players: params[:places].to_i.clamp(2, 6))
      room.record!("create", "Стол открыт")
      room
    end
    return redirect_to club_path, alert: "У вас уже 5 столов. Закройте пустой стол." unless table
    redirect_to table_path(table), notice: "Стол создан. Пригласите друзей и займите место."
  end

  def close
    room = PokerTable.open.where(owner: current_user).find(params[:id])
    room.with_lock do
      if room.table_seats.active.exists?
        return redirect_to club_path, alert: "Закрыть можно только пустой стол."
      end
      room.update!(active: false)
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
end
