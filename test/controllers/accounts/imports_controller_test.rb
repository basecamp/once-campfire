require "test_helper"

class Accounts::ImportsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
  end

  test "new offers to start fresh only while there are no messages" do
    get new_account_import_url
    assert_response :success
    assert_select "a[href='#{root_path}']", count: 0

    Boost.delete_all
    Message.delete_all

    get new_account_import_url
    assert_select "a[href='#{root_path}']", text: "Start fresh instead"
  end

  test "create starts the import and shows its progress" do
    assert_enqueued_with job: ImportJob do
      post account_imports_url, params: { import: { export: fixture_file_upload("imports/discord.zip", "application/zip") } }
    end

    import = Import.last
    assert_equal users(:david), import.creator
    assert_redirected_to account_import_url(import)

    get account_import_url(import)
    assert_response :success
    assert_select ".spinner"
  end

  test "show goes to the first room once the import is done" do
    import = Import.create!(creator: users(:david), status: :completed, export: fixture_file_upload("imports/discord.zip", "application/zip"))

    get account_import_url(import)
    assert_redirected_to room_url(Room.original)
  end

  test "show explains a failed import" do
    import = Import.create!(creator: users(:david), status: :failed, error: "This isn't a Slack or Discord export",
      export: fixture_file_upload("imports/discord.zip", "application/zip"))

    get account_import_url(import)
    assert_select "p", text: "This isn't a Slack or Discord export"
  end

  test "only administrators can import" do
    sign_in :jz

    get new_account_import_url
    assert_response :forbidden

    post account_imports_url, params: { import: { export: fixture_file_upload("imports/discord.zip", "application/zip") } }
    assert_response :forbidden
  end
end
