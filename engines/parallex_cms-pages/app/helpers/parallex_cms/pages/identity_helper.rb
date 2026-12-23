# frozen_string_literal: true

module ParallexCms
  module Pages
    # Draws the identity the owner saved at /manage/identity: the logo and tagline at the top of every page, and
    # the favicon and sharing picture in the page head. Each draws nothing until the owner has set it, so a site
    # with no identity looks as it did before.
    module IdentityHelper
      # The site's name for the page head and header: the business name when the owner saved one, else `default`.
      def parallex_site_name(default = nil)
        setting = parallex_identity_setting
        (setting&.display_name.presence || default).to_s.presence
      end

      # In <head>: the favicon and touch icon, and the logo as the sharing picture on a page with none of its own.
      def parallex_site_head
        setting = parallex_identity_setting
        return "".html_safe unless setting

        parts = []
        if (icon = parallex_identity_file(setting.favicon))
          parts << tag.link(rel: "icon", href: main_app.url_for(icon))
          parts << tag.link(rel: "apple-touch-icon", href: main_app.url_for(icon))
        end
        if !content_for?(:image) && (logo = parallex_identity_file(setting.logo))
          url = main_app.url_for(logo)
          parts << tag.meta(property: "og:image", content: url)
          parts << tag.meta(name: "twitter:image", content: url)
        end
        safe_join(parts, "\n")
      end

      # At the top of the page: the logo (or the name, with no logo) linking home, and the tagline.
      def parallex_site_header
        setting = parallex_identity_setting
        return "".html_safe unless setting

        name = parallex_site_name
        logo = parallex_identity_file(setting.logo)
        return "".html_safe unless logo || setting.tagline.present? || name.present?

        beside = logo && name.present? && setting.has_attribute?(:show_name_with_logo) && setting.show_name_with_logo?
        mark = if logo
          picture = image_tag(main_app.url_for(logo), alt: (beside ? "" : setting.logo.alt_text.presence || name || "Home"), style: "max-height:5rem;width:auto;display:block")
          if beside
            tag.span(safe_join([picture, tag.strong(name, class: "site-name")]), style: "display:inline-flex;align-items:center;gap:.75rem")
          else
            picture
          end
        else
          tag.strong(name)
        end
        parts = [link_to(mark, "/", class: "site-logo", style: "text-decoration:none")]
        parts << tag.p(setting.tagline, class: "site-tagline", style: "margin:.25rem 0 0") if setting.tagline.present?
        tag.header(safe_join(parts), class: "site-identity", style: "padding:1rem 0")
      end

      private

      def parallex_identity_setting
        return nil unless defined?(ParallexCms::Pages::Setting) && ParallexCms::Pages::Setting.table_exists?
        return nil unless ParallexCms::Pages::Setting.column_names.include?("tagline")

        ParallexCms::Pages::Setting.first
      rescue ActiveRecord::StatementInvalid
        nil
      end

      def parallex_identity_file(medium)
        file = medium&.file
        file if file&.attached?
      end
    end
  end
end
