require "yaml"

module Gempilot
  class RBSCollection
    ## The text of an +rbs_collection.yaml+ with a new +gems:+ list, edited in place: only the list's
    ## own text changes, so comments and other settings stay as they were. Built with the text, its
    ## Outline, the list the text gives and the new list.
    ##
    ##   text = "gems:\n  # templates\n  - name: erb\n  - name: cgi\n"
    ##   outline = Gempilot::RBSCollection::Outline.new(text, filename: "rbs_collection.yaml") { YAML.safe_load(it) }
    ##   from = [{ "name" => "erb" }, { "name" => "cgi" }]
    ##   to = [{ "name" => "erb" }, { "name" => "json" }]
    ##   Gempilot::RBSCollection::GemsEdit.new(text, outline, from:, to:).to_s
    ##   # => "gems:\n  # templates\n  - name: erb\n  - name: json\n"
    class GemsEdit
      INDENT = "  ".freeze
      DASH = /\A[ \t]*-(?:[ \t]|\z)/
      BLANK = /\A[ \t]*\z/
      DOCUMENT_END = /\A\.\.\.(?:[ \t]|\z)/
      COMMENT = /#.*/
      PROPERTIES = /\A(?:[!&]\S*(?:[ \t]+|\z))*/
      private_constant :INDENT, :DASH, :BLANK, :DOCUMENT_END, :COMMENT, :PROPERTIES

      def initialize(text, outline, from:, to:)
        @text = text
        @lines = TextLines.new(text)
        @outline = outline
        @key, @value = outline.find_setting("gems")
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

      attr_reader :text, :lines, :outline, :key, :value, :from, :to

      def splices
        return setting_at_end unless value
        return block_list_splices if block?(value)

        inline_splices
      end

      def setting_at_end
        listing = to.empty? ? " []#{newline}" : newline + block_lines(to, margin + INDENT)
        insertion(document_end, "#{margin}gems:#{listing}")
      end

      # The blanks before the top-level settings, where a new gems: key goes.
      def margin = " " * (outline.settings_column || 0)

      # Where the document ends: before a "..." marker, or at the end of the text.
      def document_end
        marker = lines.find_index { it.match?(DOCUMENT_END) }
        marker ? line_start(marker) : text.length
      end

      def inline_splices
        after = line_start(value.end_line + 1)
        [[inline_span, inline_replacement], *insertion(after, inner_comments + block_lines(to, list_indent))]
      end

      # The text the new list replaces: the lines of a value that starts a line of its own, or else
      # the value, after a list's tag or anchor, with the blanks before it.
      def inline_span
        return own_lines if own_line?

        start = replaced_start
        (start - text[...start][/[ \t]*\z/].length)...end_of(value)
      end

      # Where the replaced value starts: a list after its tag or anchor, which stay; a null at its
      # own, which go with it.
      def replaced_start = value.is_a?(Psych::Nodes::Sequence) ? properties_end(value) : start_of(value)

      def own_lines = line_start(value.start_line)...line_start(value.end_line + 1)

      def inline_replacement
        return "" unless to.empty?

        own_line? ? "#{indentation(value.start_line)}[]#{newline}" : " []"
      end

      # Whether the value has text and starts a line of its own, nothing that stays before it.
      def own_line? = !empty?(value) && text[line_start(value.start_line)...replaced_start].match?(BLANK)

      def list_indent = (" " * key.start_column) + INDENT

      def inner_comments
        gaps
          .flat_map { TextLines.new(it).filter_map { |line| line[COMMENT] } }
          .map { "#{list_indent}#{it}#{newline}" }
          .join
      end

      # The replaced text outside a list's scalars: brackets, braces, commas, colons, blanks and
      # comments. A null's own text holds no "#", so all of its replaced text counts.
      def gaps
        return [text[inline_span]] unless value.is_a?(Psych::Nodes::Sequence)

        list_gaps
      end

      def list_gaps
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
        return properties_end(value) if properties_end(value) > start_of(value)

        text.index(":", end_of(key)) + 1
      end

      # Where the tags and anchors that start +node+'s text end.
      def properties_end(node)
        start_of(node) + lines[node.start_line][node.start_column..].to_s[PROPERTIES].rstrip.length
      end

      # The splice that puts +insert+ at +at+; no splice for nothing to insert.
      def insertion(at, insert)
        return [] if insert.empty?

        [[at...at, break_before?(at) ? newline + insert : insert]]
      end

      # Whether text put at +at+ needs a line break before it: at the end of a text whose last line
      # has none, unless the edit replaces that line.
      def break_before?(at) = at == text.length && !lines.ends_with_break? && !last_line_replaced?

      # Whether the edit replaces the text's last line: the line of a dropped last entry, or of a
      # value on lines of its own, when that line ends the text.
      def last_line_replaced?
        return false unless value

        block?(value) ? !keeps.last : own_line?
      end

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
