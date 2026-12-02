class AccountsController < ApplicationController
  before_action :ensure_not_guest
  before_action :ensure_can_administer, only: :update
  before_action :set_account

  def edit
    users = User.visible_to(Current.user).ordered
    @administrators = users.administrator
    @guests = users.guest
    set_page_and_extract_portion_from users.member, per_page: 500
  end

  def update
    @account.update!(account_params)
    redirect_to edit_account_url, notice: "✓"
  end

  private
    def set_account
      @account = Current.account
    end

    def account_params
      params.require(:account).permit(:name, :logo, settings: {})
    end
end
