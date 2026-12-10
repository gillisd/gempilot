require "yaml"

module Gempilot
  class RBSCollection
    ## The text of an +rbs_collection.yaml+ with a new +gems:+ list, edited in place: only the list's
    ## own text changes, so comments and other settings stay as they were. Built with the text, its
    ## +gems+ setting as Outline#find_setting gives it, the list the text gives and the new list.
    ##
    ##   text = "gems:\n  # templates\n  - name: erb\n  - name: cgi\n"
    ##   setting = Gempilot::RBSCollection::Outline.new(text, filename: "rbs_collection.yaml") { YAML.safe_load(it) }
    ##                                              .find_setting("gems")
    ##   from = [{ "name" => "erb" }, { "name" => "cgi" }]
    ##   to = [{ "name" => "erb" }, { "name" => "json" }]
    ##   Gempilot::RBSCollection::GemsEdit.new(text, setting, from:, to:).to_s
    ##   # => "gems:\n  # templates\n  - name: erb\n  - name: json\n"
    class GemsEdit
      INDENT = "  ".freeze
      private_constant :INDENT

      def initialize(text, setting, from:, to:)
        @newline = text[/\r?\n/] || "\n"
        @text = text.end_with?("\n") ? text : "#{text}#{newline}"
        @key, @value = setting
        @from = from
        @to = to
      end

      ## The edited text. A block list loses the lines of the entries the new list drops and gains
      ## the new entries after its last; a list written inline (<tt>gems: []</tt>) or left null
      ## becomes a block list under its key; a text without +gems:+ gets the list at its end.
      def to_s
        splices
          .sort_by { |range, _insert| range.begin }
          .reverse
          .each_with_object(text.dup) { |(range, insert), edited| edited[range] = insert }
      end

      private

      attr_reader :text, :newline, :key, :value, :from, :to

      def splices
        return [setting_at_end] unless value
        return block_list_splices if block?(value)

        inline_splices
      end

      def setting_at_end
        listing = to.empty? ? " []#{newline}" : newline + block_lines(to, INDENT)
        [text.length...text.length, "gems:#{listing}"]
      end

      def inline_splices
        return [[inline_span, " []"]] if to.empty?

        after = line_start(value.end_line + 1)
        [[inline_span, ""], [after...after, block_lines(to, INDENT)]]
      end

      # The value and the blanks before it on its line.
      def inline_span
        start = offset(value.start_line, value.start_column)
        start -= text[...start][/[ \t]*\z/].length
        start...offset(value.end_line, value.end_column)
      end

      def block_list_splices = [*dropped_items.map { [lines_of(it), ""] }, *addition, *emptying]

      def addition
        return [] if added.empty?

        after = line_start(last_line(items.last) + 1)
        [[after...after, block_lines(added, lines.fetch(items.first.start_line)[/\A[ \t]*/])]]
      end

      def emptying
        return [] unless to.empty?

        colon = text.index(":", offset(key.end_line, key.end_column)) + 1
        [[colon...colon, " []"]]
      end

      def items = value.children

      # Whether the new list keeps each entry the text gives, matching the new list's entries in order.
      def keeps = @keeps ||= from.each_with_object([]) { |entry, kept| kept << (entry == to[kept.count(true)]) }

      def dropped_items = items.reject.with_index { |_item, index| keeps[index] }

      def added = to.drop(keeps.count(true))

      def lines_of(item) = line_start(item.start_line)...line_start(last_line(item) + 1)

      # A block collection ends where the next token starts, so its last line is its last child's;
      # a node that ends at the start of a line ends on the line before.
      def last_line(node)
        return last_line(node.children.last) if block?(node)

        node.end_column.zero? ? node.end_line - 1 : node.end_line
      end

      def block?(node)
        case node
        when Psych::Nodes::Sequence then node.style == Psych::Nodes::Sequence::BLOCK
        when Psych::Nodes::Mapping then node.style == Psych::Nodes::Mapping::BLOCK
        else false
        end
      end

      def block_lines(list, indent) = YAML.dump(list).delete_prefix("---\n").gsub(/^/, indent).gsub("\n", newline)

      def offset(line, column) = line_start(line) + column

      def line_start(line) = line_starts.fetch(line)

      def line_starts
        @line_starts ||= lines.each_with_object([0]) { |line, starts| starts << (starts.last + line.length) }
      end

      def lines = @lines ||= text.lines
    end
  end
end
