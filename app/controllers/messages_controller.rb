class MessagesController < ApplicationController
  include ActiveStorage::SetCurrent, RoomScoped

  before_action :set_room, except: :create
  before_action :set_message, only: %i[ show edit update destroy ]
  before_action :ensure_can_administer, only: %i[ edit update destroy ]
  around_action :cache_read_response, only: :index

  layout false, only: :index

  rescue_from ActiveRecord::RecordInvalid do |error|
    render plain: error.record.errors.full_messages.to_sentence, status: :unprocessable_content
  end

  def index
    @messages = find_paged_messages

    if @messages.any?
      body = render_to_string(:index)
      # Creator, body and boost edits can change HTML without touching messages.
      fresh_when etag: Digest::SHA256.hexdigest(body), template: false
      unless performed?
        response.content_type = "text/html"
        self.response_body = body
      end
    else
      head :no_content
    end
  end

  def create
    set_room
    @message = @room.messages.create_with_attachment!(message_params)
    @message.association(:boosts).target = []

    # Both deliveries contain the same token-free, viewer-independent markup.
    @message_html = render_to_string partial: "messages/message", formats: :html, locals: { message: @message }
    @message.broadcast_create(html: @message_html)
    deliver_webhooks_to_bots
  rescue ActiveRecord::RecordNotFound
    render action: :room_not_found, status: :not_found
  end

  def show
  end

  def edit
  end

  def update
    @message.update_with_attachment!(message_params)

    @message.broadcast_replace_to @room, :messages, target: [ @message, :presentation ], partial: "messages/presentation", attributes: { maintain_scroll: true }

    respond_to do |format|
      format.html { redirect_to room_message_url(@room, @message) }
      format.json { render :show }
    end
  end

  def destroy
    @message.destroy
    @message.broadcast_remove
  end

  private
    def set_message
      @message = @room.messages.find(params[:id])
    end

    def ensure_can_administer
      head :forbidden unless Current.user.can_administer?(@message)
    end


    def find_paged_messages
      case
      when params[:before].present?
        @room.messages.with_presentation.page_before(@room.messages.find(params[:before]))
      when params[:after].present?
        @room.messages.with_presentation.page_after(@room.messages.find(params[:after]))
      else
        @room.messages.with_presentation.last_page
      end
    end


    def message_params
      params.require(:message).permit(:body, :attachment, :client_message_id)
    end


    def deliver_webhooks_to_bots
      bots_eligible_for_webhook.excluding(@message.creator).each { |bot| bot.deliver_webhook_later(@message) }
    end

    def bots_eligible_for_webhook
      @room.direct? ? @room.users.active_bots : @message.mentionees.active_bots
    end
end
