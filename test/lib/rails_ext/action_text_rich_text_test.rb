require "test_helper"

class ActionText::RichTextTest < ActiveSupport::TestCase
  test "nil? follows the body without parsing a stored one" do
    assert ActionText::RichText.new.nil?
    assert_not ActionText::RichText.new(body: "<div>Hello</div>").nil?
    assert_raises(ActiveModel::MissingAttributeError) { ActionText::RichText.select(:id).first.nil? }

    stored = action_text_rich_texts(:first)
    ActionText::Content.expects(:new).never
    assert_not ActionText::RichText.find(stored.id).nil?

    stored.update_column :body, nil
    assert ActionText::RichText.find(stored.id).nil?
  end
end
