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
      PROPERTY = /\A[!&]/
      TRAILER = /[ \t]*(?:#.*)?\z/
      private_constant :INDENT, :DASH, :BLANK, :DOCUMENT_END, :COMMENT, :PROPERTY, :TRAILER

      def initialize(text, setting, from:, to:)
        @text = text
        @lines = TextLines.new(text)
        @key, @value = setting
        @from = from
        @to = to
      end

      ## The edited text.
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
        start = start_of(value)
        (start - text[...start][/[ \t]*\z/].length)...end_of(value)
      end

      def inner_comments
        return "" unless value.is_a?(Psych::Nodes::Sequence)

        gaps.flat_map { TextLines.new(it).filter_map { |line| line[COMMENT] } }.map { "#{INDENT}#{it}#{newline}" }.join
      end

      # A bracketed list's text outside its scalars: brackets, braces, commas, colons, blanks and comments.
      def gaps
        bounds = value.to_a.grep(Psych::Nodes::Scalar).flat_map { [start_of(it), end_of(it)] }
        [inline_span.begin, *bounds, inline_span.end].each_slice(2).map { |first, last| text[first...last] }
      end

      def block_list_splices = [*dropped_items.map { [span_of(it), ""] }, *addition, *emptying]

      def addition
        insertion(line_start(end_line(items.last) + 1), block_lines(added, indentation(dash_line(items.first))))
      end

      def emptying
        at = empty_list_at if to.empty?
        at ? [[at...at, " []"]] : []
      end

      # Where an emptied block list's "[]" goes: after its tag or anchor, or else after the key's colon.
      def empty_list_at
        return start_of(value) + properties(value).length if text[start_of(value)..].match?(PROPERTY)

        text.index(":", end_of(key)) + 1
      end

      # The tags and anchors that start +node+'s text, without the blanks and comment after them.
      def properties(node) = lines[node.start_line][node.start_column..].sub(TRAILER, "")

      # The splice that puts +insert+ at +at+; no splice for nothing to insert.
      def insertion(at, insert)
        return [] if insert.empty?

        [[at...at, break_before?(at) ? newline + insert : insert]]
      end

      # Whether text put at +at+ needs a line break before it: at the end of a text whose last line
      # has none, unless that line goes with a dropped entry.
      def break_before?(at) = at == text.length && !lines.ends_with_break? && !(block?(value) && !keeps.last)

      def items = value.children

      # Whether the new list keeps each entry the text gives, matching the new list's entries in order.
      def keeps = @keeps ||= from.each_with_object([]) { |entry, kept| kept << (entry == to[kept.count(true)]) }

      def dropped_items = items.reject.with_index { |_item, index| keeps[index] }

      def added = to.drop(keeps.count(true))

      def span_of(item) = line_start(dash_line(item))...line_start(end_line(item) + 1)

      # The line of an entry's dash: its first line, or the nearest line above it that starts with
      # one; its first line when none does, as after an explicit key's colon.
      def dash_line(item) = item.start_line.downto(0).find { lines[it].match?(DASH) } || item.start_line

      # An entry's last line: its last node's, or the last of the comment lines right after it
      # that are indented deeper than its dash.
      def end_line(item)
        last = last_line(item)
        depth = indentation(dash_line(item)).length
        following = ((last + 1)...lines.size).take_while { lines[it].match?(BLANK) || comment_under?(it, depth) }
        following.rfind { comment_under?(it, depth) } || last
      end

      def comment_under?(line, depth) = lines[line].match?(/\A[ \t]{#{depth + 1},}#/)

      # A block collection ends where the next token starts, so its last line is that of its last
      # child with text: libyaml puts a value the text leaves out at the next token. A node that ends
      # at the start of a line ends on the line before.
      def last_line(node)
        return node.end_column.zero? ? node.end_line - 1 : node.end_line unless block?(node)

        child = node.children.rfind { !empty?(it) }
        child ? last_line(child) : node.start_line
      end

      def empty?(node) = node.is_a?(Psych::Nodes::Scalar) && start_of(node) == end_of(node)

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

      def start_of(node) = lines.offset(node.start_line, node.start_column)

      def end_of(node) = lines.offset(node.end_line, node.end_column)

      def line_start(line) = lines.offset(line, 0)
    end
  end
end
