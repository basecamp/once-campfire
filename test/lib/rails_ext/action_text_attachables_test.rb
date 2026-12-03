require "test_helper"

class ActionText::AttachmentTest < ActiveSupport::TestCase
  setup do
    @user = users(:david)
  end

  test "from_node" do
    html = %Q(<action-text-attachment sgid="#{@user.attachable_sgid}"></action-text-attachment>)
    node = ActionText::Fragment.wrap(html).find_all(ActionText::Attachment.tag_name).first

    attachment = ActionText::Attachment.from_node(node)
    assert_equal @user, attachment.attachable
  end

  test "from_node with a Rails 7 SGID" do
    html = %Q(<action-text-attachment sgid="#{rails7_sgid_for(@user)}"></action-text-attachment>)
    node = ActionText::Fragment.wrap(html).find_all(ActionText::Attachment.tag_name).first

    attachment = ActionText::Attachment.from_node(node)
    assert_equal @user, attachment.attachable
  end

  test "a rich text body resolves a Rails 7 SGID through from_node" do
    html = %Q(<action-text-attachment sgid="#{rails7_sgid_for(@user)}"></action-text-attachment>)

    assert_equal [ @user ], ActionText::Content.new(html).attachments.map(&:attachable)
  end

  test "from_node with an invalid SGID" do
    # A Room is not attachable; mint the sgid an attachable would carry
    # (`ActionText::Attachable#attachable_sgid` is exactly this call).
    sgid = rooms(:pets).to_sgid(expires_in: nil, for: ActionText::Attachable::LOCATOR_NAME).to_s

    html = %Q(<action-text-attachment sgid="#{sgid}invalid"></action-text-attachment>)
    node = ActionText::Fragment.wrap(html).find_all(ActionText::Attachment.tag_name).first

    attachment = ActionText::Attachment.from_node(node)
    assert_kind_of ActionText::Attachables::MissingAttachable, attachment.attachable
  end

  private
    def rails7_sgid_for(record)
      marshaled_gid = Base64.urlsafe_encode64(Marshal.dump(record.to_gid.to_s))
      rails7_payload = { "_rails" => { "message" => marshaled_gid, "exp" => nil, "pur" => "attachable" } }
      "#{Base64.strict_encode64(JSON.generate(rails7_payload))}--invalidsignature"
    end
end
