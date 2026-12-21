# frozen_string_literal: true

module OsparnaCms
  module Pages
    # `osparna_pages_menu` in a layout draws the site menu from the pages the owner marked "show in menu".
    module MenuHelper
      def osparna_pages_menu
        return "".html_safe unless defined?(OsparnaCms::Pages::Page) && OsparnaCms::Pages::Page.table_exists?

        pages = OsparnaCms::Pages::Page.in_menu.to_a
        return "".html_safe if pages.empty?

        links = pages.map do |page|
          tag.li(link_to(page.menu_title, page.home? ? "/" : "/#{page.slug}"))
        end
        tag.nav(tag.ul(safe_join(links), style: "display:flex;flex-wrap:wrap;gap:1.25rem;list-style:none;margin:0;padding:1rem 0"),
                "aria-label": "Main")
      rescue ActiveRecord::StatementInvalid
        "".html_safe
      end
    end
  end
end
