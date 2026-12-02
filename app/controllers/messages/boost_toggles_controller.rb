# Clicking a reaction pill, or an emoji in the picker, adds the user's boost with that
# content or takes it away if they had already given it.
class Messages::BoostTogglesController < Messages::BoostsController
  def create
    @message.toggle_boost(boost_params[:content])

    broadcast_reactions
    redirect_to message_boosts_url(@message)
  end
end
