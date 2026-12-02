class Messages::BoostsController < ApplicationController
  before_action :set_message
  before_action :set_boost, only: :destroy

  def index
  end

  def new
  end

  def create
    @boost = @message.boosts.create!(boost_params)

    broadcast_reactions
    redirect_to message_boosts_url(@message)
  end

  def destroy
    @boost.destroy!

    broadcast_reactions
  end

  private
    def set_message
      @message = Current.user.reachable_messages.find(params[:message_id])
    end

    def set_boost
      @boost = @message.boosts.find_by!(id: params[:id], booster: Current.user)
    end

    def boost_params
      params.require(:boost).permit(:content)
    end

    # Reactions are grouped by content, so a change to one boost can change a pill's count or
    # remove it altogether. Re-render the message's reactions rather than patching one boost.
    def broadcast_reactions
      Turbo::StreamsChannel.broadcast_update_to @message.room, :messages,
        target: helpers.dom_id(@message, :boosts), partial: "messages/boosts/reactions",
        locals: { message: @message }, attributes: { maintain_scroll: true }
    end
end
