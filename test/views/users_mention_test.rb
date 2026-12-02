require "test_helper"

class UsersMentionTest < ActionView::TestCase
  test "a mention shows the person's name without their picture" do
    render partial: "users/mention", locals: { user: users(:kevin) }

    assert_select ".mention", text: users(:kevin).name
    assert_select ".mention img", count: 0
  end
end
