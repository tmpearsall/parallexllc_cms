# frozen_string_literal: true

require "csv"

module ParallexCms
  module Commerce
    # Loads the shop's colors and its color map from a spreadsheet saved as CSV, and writes the same sheet back
    # out, so the owner can edit the whole map in a spreadsheet. It first reads the sheet without saving anything
    # (so the owner can check it), then saves.
    #
    # One row is one color. The columns color, hex and group describe the color; every other column is a
    # material, maker or supplier, and its box says whether the color comes in it. A column that is in the
    # sheet is made to match the sheet (a blank box removes the color from it); a column that is not in the
    # sheet, and a color that is not in the sheet, are left alone. Nothing is ever deleted.
    class PaletteImport
      COLUMNS = {
        "color" => "Required. The color's name, such as Navy or Walnut. A name already in the shop updates that color.",
        "hex" => "The color's own shade, like #1f3a93. Required for a new color. Left blank for an old one, it is kept as it is.",
        "group" => "Optional. A heading to keep colors together, such as Woods. Blank keeps the old one, or Colors for a new color.",
        "(any other column)" => "A material, maker or supplier, such as PLA, PETG or Gabor. In each box write stock (on your shelf) " \
                                "or special (you order it in, so it takes longer), or leave it blank if the color does not come in it. " \
                                "To give the real shade there, add it: stock #1f3a93."
      }.freeze
      HEADER_ALIASES = { "name" => "color", "colour" => "color", "shade" => "hex", "group name" => "group" }.freeze
      STATES = {
        "stock" => "stock", "in stock" => "stock", "yes" => "stock", "y" => "stock", "x" => "stock",
        "special" => "special", "special order" => "special"
      }.freeze
      NOTHING = ["", "no", "n", "-", "none", "not offered"].freeze
      MAX_ROWS = 500
      MAX_SOURCES = 20

      Row = Struct.new(:line, :name, :action, :message, :hex, :group, :cells, keyword_init: true) do
        def error?
          action == :error
        end
      end

      Result = Struct.new(:rows, :sources, :fatal, keyword_init: true) do
        def counts
          rows.group_by(&:action).transform_values(&:size)
        end

        def errors?
          fatal.present? || rows.any?(&:error?)
        end
      end

      # The shop's colors and map as a sheet, ready to be edited and loaded back.
      def self.export_csv
        sources = PaletteColor.sources
        CSV.generate do |csv|
          csv << ["color", "hex", "group", *sources]
          PaletteColor.in_order.includes(:entries).each do |color|
            csv << [color.name, color.hex, color.group_name, *sources.map { |source| export_cell(color, source) }]
          end
        end
      end

      def self.export_cell(color, source)
        entry = color.entry_for(source)
        return nil unless entry

        [entry.availability, entry.hex].compact.join(" ")
      end

      # A small sheet to start from.
      def self.sample_csv
        CSV.generate do |csv|
          csv << %w[color hex group PLA PETG ASA]
          csv << ["Black", "#1c1c1c", "Colors", "stock", "stock", "stock"]
          csv << ["White", "#f2f2f2", "Colors", "stock", "stock", "special"]
          csv << ["Navy", "#1f3a93", "Colors", "stock", "stock #213f8c", "special #25408a"]
          csv << ["Walnut", "#5c4033", "Woods", "stock", nil, nil]
        end
      end

      def initialize(text)
        @text = text.to_s.delete_prefix("\uFEFF")
      end

      def preview
        parse
      end

      # Saves every row without a problem. Returns { create:, update:, boxes: } or, when the sheet cannot be
      # read at all, the Result that says why.
      def apply!
        result = parse
        return result if result.fatal

        counts = { create: 0, update: 0, boxes: 0 }
        PaletteColor.transaction do
          result.rows.reject(&:error?).each { |row| save_row(row, counts) }
        end
        counts
      end

      private

      def parse
        table = CSV.parse(@text, headers: true, skip_blanks: true)
        headers = table.headers.map { |header| normalize_header(header) }
        return fatal("The sheet needs a column called color.") unless headers.include?("color")

        sources = headers.reject { |header| header.empty? || %w[color hex group].include?(header) }
                         .map { |header| known_source(header) }.uniq(&:downcase)
        return fatal("That is more than #{MAX_SOURCES} materials, makers or suppliers. Split the sheet.") if sources.size > MAX_SOURCES

        records = table.map.with_index(2) { |row, line| [line, headers.zip(row.fields).to_h { |h, v| [h, v.to_s.squish] }] }
        records.reject! { |_, values| values.values.all?(&:empty?) }
        return fatal("The sheet has no colors in it.") if records.empty?
        return fatal("That is more than #{MAX_ROWS} colors. Split the sheet.") if records.size > MAX_ROWS

        Result.new(rows: build_rows(records, sources), sources: sources)
      rescue CSV::MalformedCSVError => e
        fatal("That file could not be read as a spreadsheet (#{e.message.split(' in line').first}). Save it as CSV and try again.")
      end

      def fatal(message)
        Result.new(rows: [], sources: [], fatal: message)
      end

      def normalize_header(header)
        text = header.to_s.squish
        text = HEADER_ALIASES.fetch(text.downcase, text)
        %w[color hex group].include?(text.downcase) ? text.downcase : text
      end

      # The shop's own spelling when the column is one it already has (so "pla" joins "PLA").
      def known_source(name)
        PaletteColor.sources.find { |existing| existing.casecmp?(name) } || name
      end

      def build_rows(records, sources)
        seen = {}
        records.map do |line, values|
          name = values["color"].to_s
          next error_row(line, name, "This row has no color name.") if name.empty?
          next error_row(line, name, "The color #{name} is in the sheet twice. Only the first is used.") if seen[name.downcase]

          seen[name.downcase] = true
          build_row(line, name, values, sources)
        end
      end

      def build_row(line, name, values, sources)
        color = PaletteColor.includes(:entries).find_by("lower(name) = ?", name.downcase)
        hex = values["hex"].to_s.downcase
        hex = "##{hex}" if hex.match?(/\A\h{6}\z/)
        problem = color_problem(color, hex)
        return error_row(line, name, problem) if problem

        cells = {}
        sources.each do |source|
          cell = read_cell(values[source_header(values, source)].to_s)
          return error_row(line, name, "#{source}: #{cell}.") if cell.is_a?(String)

          cells[source] = cell
        end
        Row.new(line: line, name: color&.name || name, action: color ? :update : :create, hex: hex.presence,
                group: values["group"].to_s.presence, cells: cells, message: describe(color, cells))
      end

      def source_header(values, source)
        values.keys.find { |key| key.casecmp?(source) } || source
      end

      def color_problem(color, hex)
        return "A new color needs a hex shade such as #1f3a93." if color.nil? && hex.empty?
        return "The hex #{hex} is not a color such as #1f3a93." if hex.present? && !hex.match?(PaletteColor::HEX)

        nil
      end

      # [state, shade] for a box, [nil, nil] for "not here", or a sentence when the box cannot be understood.
      def read_cell(text)
        word = text.squish.downcase
        return [nil, nil] if NOTHING.include?(word)

        shade = nil
        if (match = word.match(/\A(.*?)\s*(#\h{6})\z/))
          word = match[1]
          shade = match[2]
        end
        word = "stock" if word.empty? && shade
        state = STATES[word]
        return "#{text.inspect} is not understood. Write stock or special, or leave the box blank" unless state

        [state, shade]
      end

      def describe(color, cells)
        changed = cells.count { |source, cell| box_changes?(color, source, cell) }
        parts = []
        parts << (color ? "color kept, details updated" : "new color")
        parts << (changed.zero? ? "no box changes" : "#{changed} #{changed == 1 ? 'box changes' : 'boxes change'}")
        parts.join("; ")
      end

      def box_changes?(color, source, cell)
        entry = color&.entry_for(source)
        state, shade = cell
        return !state.nil? if entry.nil?

        entry.availability != state || entry.hex != shade
      end

      def error_row(line, name, message)
        Row.new(line: line, name: name, action: :error, message: message, cells: {})
      end

      def save_row(row, counts)
        color = PaletteColor.find_by("lower(name) = ?", row.name.downcase) || PaletteColor.new(name: row.name, position: next_position)
        creating = color.new_record?
        color.hex = row.hex if row.hex
        color.group_name = row.group if row.group
        color.save!
        row.cells.each do |source, (state, shade)|
          counts[:boxes] += 1 if box_changes?(color, source, [state, shade])
          state ? color.set_source(source, state, shade) : color.clear_source(source)
        end
        counts[creating ? :create : :update] += 1
      end

      def next_position
        (PaletteColor.maximum(:position) || 0) + 1
      end
    end
  end
end
