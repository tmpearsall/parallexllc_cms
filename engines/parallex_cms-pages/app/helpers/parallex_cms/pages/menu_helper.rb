# frozen_string_literal: true

module ParallexCms
  module Pages
    # `parallex_pages_menu` in a layout draws the site menu from the pages the owner marked "show in menu".
    # A page's sub-pages that are in the menu are listed under it.
    module MenuHelper
      def parallex_pages_menu
        return "".html_safe unless defined?(ParallexCms::Pages::Page) && ParallexCms::Pages::Page.table_exists?

        pages = ParallexCms::Pages::Page.in_menu.to_a
        return "".html_safe if pages.empty?

        links = pages.map do |page|
          subs = page.menu_children.to_a
          sub_list = subs.empty? ? "".html_safe : tag.ul(safe_join(subs.map { |sub| tag.li(link_to(sub.menu_title, sub.menu_href)) }),
            style: "list-style:none;margin:.25rem 0 0;padding:0 0 0 1rem")
          tag.li(safe_join([link_to(page.menu_title, page.menu_href), sub_list]))
        end
        tag.nav(tag.ul(safe_join(links), style: "display:flex;flex-wrap:wrap;gap:1.25rem;list-style:none;margin:0;padding:1rem 0"),
                "aria-label": "Main")
      rescue ActiveRecord::StatementInvalid
        "".html_safe
      end
    end
  end
end
