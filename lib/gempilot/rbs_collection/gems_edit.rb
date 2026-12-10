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
      DASH = /\A[ \t]*-(?:[ \t]|\z)/
      BLANK = /\A[ \t]*\z/
      DOCUMENT_END = /\A\.\.\.(?:[ \t]|\z)/
      COMMENT = /#.*/
      private_constant :INDENT, :DASH, :BLANK, :DOCUMENT_END, :COMMENT

      def initialize(text, setting, from:, to:)
        @text = text
        @lines = TextLines.new(text)
        @key, @value = setting
        @from = from
        @to = to
      end

      ## The edited text. A block list loses the lines of each entry the new list drops, from its
      ## dash to its last line and the comment lines indented under it, and gains the new entries
      ## after its last. A null or bracketed list becomes a block list under its key, with any
      ## comments from inside its brackets above its entries. A text without +gems:+ gets the list
      ## at the end of its document.
      def to_s
        splices
          .sort_by { |range, _insert| range.begin }
          .reverse
          .each_with_object(text.dup) { |(range, insert), edited| edited[range] = insert }
      end

      private

      attr_reader :text, :lines, :key, :value, :from, :to

      def splices
        return setting_at_end unless value
        return block_list_splices if block?(value)

        inline_splices
      end

      def setting_at_end
        listing = to.empty? ? " []#{newline}" : newline + block_lines(to, INDENT)
        marker = lines.find_index { it.match?(DOCUMENT_END) }
        insertion(marker ? line_start(marker) : text.length, "gems:#{listing}")
      end

      def inline_splices
        after = line_start(value.end_line + 1)
        [[inline_span, to.empty? ? " []" : ""], *insertion(after, inner_comments + block_lines(to, INDENT))]
      end

      # The value and the blanks before it on its line.
      def inline_span
        start = offset(value.start_line, value.start_column)
        start -= text[...start][/[ \t]*\z/].length
        start...offset(value.end_line, value.end_column)
      end

      def inner_comments
        return "" unless value.is_a?(Psych::Nodes::Sequence)

        gaps.flat_map { TextLines.new(it).filter_map { |line| line[COMMENT] } }.map { "#{INDENT}#{it}#{newline}" }.join
      end

      # A bracketed list's text outside its entries: brackets, commas, blanks and comments.
      def gaps
        bounds = items.flat_map { [offset(it.start_line, it.start_column), offset(it.end_line, it.end_column)] }
        [inline_span.begin, *bounds, inline_span.end].each_slice(2).map { |first, last| text[first...last] }
      end

      def block_list_splices = [*dropped_items.map { [span_of(it), ""] }, *addition, *emptying]

      def addition
        insertion(line_start(end_line(items.last) + 1), block_lines(added, indentation(dash_line(items.first))))
      end

      def emptying
        return [] unless to.empty?

        colon = text.index(":", offset(key.end_line, key.end_column)) + 1
        [[colon...colon, " []"]]
      end

      # The splice that puts +insert+ at +at+, after a line break when +at+ ends a text whose last
      # line has none; no splice for nothing to insert.
      def insertion(at, insert)
        return [] if insert.empty?

        [[at...at, at == text.length && !lines.ends_with_break? ? newline + insert : insert]]
      end

      def items = value.children

      # Whether the new list keeps each entry the text gives, matching the new list's entries in order.
      def keeps = @keeps ||= from.each_with_object([]) { |entry, kept| kept << (entry == to[kept.count(true)]) }

      def dropped_items = items.reject.with_index { |_item, index| keeps[index] }

      def added = to.drop(keeps.count(true))

      def span_of(item) = line_start(dash_line(item))...line_start(end_line(item) + 1)

      # The line of an entry's dash: its first line, or the nearest line above it that starts with one.
      def dash_line(item) = item.start_line.downto(0).find { lines[it].match?(DASH) }

      # An entry's last line: its last node's, or the last of the comment lines right after it
      # that are indented deeper than its dash.
      def end_line(item)
        last = last_line(item)
        depth = indentation(dash_line(item)).length
        following = ((last + 1)...lines.size).take_while { lines[it].match?(BLANK) || comment_under?(it, depth) }
        following.rfind { comment_under?(it, depth) } || last
      end

      def comment_under?(line, depth) = lines[line].match?(/\A[ \t]{#{depth + 1},}#/)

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

      def block_lines(list, indent)
        return "" if list.empty?

        YAML.dump(list).delete_prefix("---\n").gsub(/^/, indent).gsub("\n", newline)
      end

      def indentation(line) = lines[line][/\A[ \t]*/]

      def newline = lines.newline

      def offset(line, column) = lines.offset(line, column)

      def line_start(line) = lines.offset(line, 0)
    end
  end
end
