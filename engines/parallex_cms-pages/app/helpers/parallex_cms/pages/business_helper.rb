# frozen_string_literal: true

module ParallexCms
  module Pages
    # Draws the business details the owner saved at /manage/business: a big tap-to-call number at the top of
    # every page, an address-and-hours block at the bottom, and the local-business data search engines read.
    # All three draw nothing until the owner has entered a name and a phone or address.
    module BusinessHelper
      def parallex_business_header
        setting = parallex_business_setting
        return "".html_safe unless setting&.display_phone.present?

        tag.p(safe_join(["Call us: ", link_to(setting.display_phone, setting.phone_link, style: "font-size:1.5rem;font-weight:700")]),
              class: "business-phone", style: "margin:0;padding:.5rem 0")
      end

      def parallex_business_footer
        setting = parallex_business_setting
        return "".html_safe unless setting

        parts = [tag.strong(setting.display_name)]
        parts << tag.address(safe_join(setting.address_lines, tag.br), style: "font-style:normal") if setting.address_lines.any?
        parts << tag.p(safe_join(["Phone: ", link_to(setting.display_phone, setting.phone_link)])) if setting.display_phone.present?
        if setting.any_hours?
          rows = setting.hours_lines.map { |day, text| tag.li("#{day}: #{text}") }
          parts << tag.ul(safe_join(rows), style: "list-style:none;margin:.5rem 0;padding:0")
        end
        parts << tag.p(setting.hours_note) if setting.hours_note.present?
        parts << tag.p("Serving #{setting.area_served}") if setting.area_served.present?
        tag.footer(safe_join(parts), class: "business-details", style: "padding:1.5rem 0")
      end

      # Local-business data for search engines. Returns nil when there is nothing to say, so the layout can
      # fall back to its plain organization data.
      def parallex_local_business_jsonld
        setting = parallex_business_setting
        return nil unless setting

        tag.script(raw(setting.local_business_json_ld_text(url: request.base_url)), type: "application/ld+json")
      end

      private

      def parallex_business_setting
        return nil unless defined?(ParallexCms::Pages::Setting) && ParallexCms::Pages::Setting.table_exists?
        return nil unless ParallexCms::Pages::Setting.column_names.include?("business_name")

        setting = ParallexCms::Pages::Setting.first
        setting if setting&.business_details?
      rescue ActiveRecord::StatementInvalid
        nil
      end
    end
  end
end
