class RoomLinksController < ApplicationController
  before_action :require_login, only: :accept
  before_action :load_room

  def show
    response.set_header("Referrer-Policy", "no-referrer")
    session[:pending_room] = { "id" => @room.id, "token" => params[:token] } unless current_user
  end

  def accept
    @room.with_lock do
      return invalid_link unless @room.active? && valid_link?
      TableInvite.create_or_find_by!(user: current_user, poker_table: @room) unless @room.owner_id == current_user.id
    end
    redirect_to table_path(@room), status: :see_other
  end

  private

  def load_room
    @room = PokerTable.open.where.not(owner_id: nil).find_by(id: params[:id])
    invalid_link unless @room && valid_link?
  end

  def valid_link?
    PokerTable.find_signed(params[:token], purpose: @room.link_purpose) == @room
  end

  def invalid_link
    redirect_to root_path, alert: "Ссылка устарела или стол закрыт. Попросите новую ссылку."
  end
end
