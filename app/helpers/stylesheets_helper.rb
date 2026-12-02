module StylesheetsHelper
  # Engines that namespace a stylesheet for their own pages, which Propshaft's :all would also
  # link on Campfire's. Mailbin, the development mail viewer, styles body, header and .btn globally.
  ENGINE_PAGE_STYLESHEETS = %r{\Amailbin/}

  def app_stylesheet_paths
    all_stylesheets_paths.grep_v(ENGINE_PAGE_STYLESHEETS)
  end
end
