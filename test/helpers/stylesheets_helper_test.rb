require "test_helper"

class StylesheetsHelperTest < ActionView::TestCase
  include Propshaft::Helper

  test "app stylesheets leave out the ones engines keep for their own pages" do
    stubs(:all_stylesheets_paths).returns(%w[ base.css lexxy.css mailbin/application.css sidebar.css ])

    assert_equal %w[ base.css lexxy.css sidebar.css ], app_stylesheet_paths
  end

  test "app stylesheets include the app's own and its gems' shared ones" do
    assert_includes app_stylesheet_paths, "workspace.css"
    assert_includes app_stylesheet_paths, "lexxy.css"
  end
end
