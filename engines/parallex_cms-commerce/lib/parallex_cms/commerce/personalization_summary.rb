# frozen_string_literal: true

module ParallexCms
  module Commerce
    # Reads back what a buyer added to a line, for a cart line and an order line alike: the picks from
    # the product's lists, then the typed note. Shops that have not run the upgrade have no picks column.
    module PersonalizationSummary
      def personalization_answers
        has_attribute?(:personalization_choices) ? (personalization_choices || {}) : {}
      end

      # "Base color: Tan; Trim color: White; Name: Sam", or "" when the buyer added nothing.
      def personalization_summary
        parts = personalization_answers.map { |name, value| "#{name}: #{value}" }
        parts << personalization_text if personalization_text.present?
        parts.join("; ")
      end
    end
  end
end
