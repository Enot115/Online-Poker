class AdminController < ApplicationController
  before_action :require_admin

  def index
    response.set_header("Cache-Control", "no-store")
    @query = params[:q].to_s.strip.first(80)
    @players = User.order(id: :desc)
    if @query.present?
      term = "%#{User.sanitize_sql_like(@query.downcase, '!')}%"
      @players = @players.where("LOWER(name) LIKE ? ESCAPE '!' OR LOWER(email) LIKE ? ESCAPE '!' OR id = ?", term, term, @query.to_i)
    end
    @page = params[:page].to_i.clamp(1, 100000)
    @players = @players.offset((@page - 1) * 20).limit(21).to_a
    @table_page = params[:table_page].to_i.clamp(1, 100000)
    @tables = PokerTable.order(active: :desc, id: :desc).offset((@table_page - 1) * 30).limit(31).to_a
    @counts = TableSeat.active.group(:poker_table_id).count
    @events = AdminEvent.order(id: :desc).limit(20)
  end

  def support
    url = params.require(:settings).fetch(:support_url).to_s.strip.presence
    current_user.with_lock do
      setting = ClubSetting.find_or_initialize_by(id: 1)
      setting.update!(support_url: url)
      audit(url ? "Ссылка поддержки обновлена" : "Ссылка поддержки отключена")
    end
    redirect_to admin_path, status: :see_other, notice: "Настройки поддержки сохранены."
  rescue ActiveRecord::RecordInvalid
    redirect_to admin_path, status: :see_other, alert: "Укажите полную публичную ссылку HTTPS без логина и пароля."
  end

  def player
    player = User.find(params[:id])
    player.with_lock do
      case params[:operation]
      when "balance"
        raw = params[:balance].to_s
        raise ArgumentError unless raw.match?(/\A[0-9]{1,10}\z/) && raw.to_i <= 2_147_483_647
        raise ArgumentError unless player.chip_balance.to_s == params[:previous]
        change = "Баланс #{player.chip_balance} → #{raw.to_i}"
        player.update!(chip_balance: raw.to_i)
      when "block", "unblock"
        return head :forbidden if player.club_admin?
        player.update!(blocked: params[:operation] == "block")
        change = player.blocked? ? "Блокировка" : "Разблокировка"
      else
        return head :unprocessable_entity
      end
      audit("#{change} · #{player.name} №#{player.id}")
    end
    if player.blocked?
      player.table_seats.active.each { |seat| seat.poker_table.release_seat!(seat.id) }
      ActionCable.server.remote_connections.where(current_user: player).disconnect(reconnect: false)
    end
    redirect_to admin_path(q: params[:q]), status: :see_other, notice: "Изменения сохранены."
  rescue ArgumentError
    redirect_to admin_path(q: params[:q]), alert: "Проверьте сумму. Если баланс изменился, повторите действие с новым значением."
  end

  def table
    room = PokerTable.find(params[:id])
    room.with_lock do
      return head :unprocessable_entity unless %w[open close].include?(params[:operation])
      if room.table_seats.active.exists?
        return redirect_to admin_path, alert: "Нельзя закрыть занятый стол."
      end
      room.update!(active: params[:operation] == "open", link_version: room.link_version + 1)
      text = room.active? ? "Стол открыт" : "Стол закрыт"
      room.record!(room.active? ? "create" : "leave", text)
      audit("#{text} · #{room.name} №#{room.id}")
    end
    redirect_to admin_path, status: :see_other
  end

  private

  def require_admin
    head :forbidden unless current_user&.club_admin?
  end

  def audit(description)
    AdminEvent.create!(actor_id: current_user.id, description:)
  end
end
