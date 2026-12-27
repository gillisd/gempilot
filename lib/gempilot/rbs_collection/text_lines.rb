module Gempilot
  class RBSCollection
    ## A YAML text's lines, split where libyaml breaks lines: at LF, CR LF, a lone CR, NEL, LS and
    ## PS. So a parse mark's line and column give an offset in the text.
    ##
    ##   lines = Gempilot::RBSCollection::TextLines.new("# note\rgems: []\r")
    ##   lines.to_a         # => ["# note", "gems: []"]
    ##   lines.offset(1, 6) # => 13
    ##   lines.newline      # => "\r"
    class TextLines
      include Enumerable

      BREAK = /\r\n|[\r\n\u0085\u2028\u2029]/
      LINE = /.*?(?:#{BREAK})|.+\z/m
      FINAL_BREAK = /(?:#{BREAK})\z/
      private_constant :BREAK, :LINE, :FINAL_BREAK

      def initialize(text)
        @text = text
      end

      ## Yields each line without its line break, and returns the lines; without a block,
      ## returns an Enumerator.
      def each(&block)
        return enum_for(:each) unless block

        lines.map { it.sub(FINAL_BREAK, "") }.each(&block)
        self
      end

      ## Line +number+, without its line break; a line past the last is empty.
      def [](number) = lines.fetch(number, "").sub(FINAL_BREAK, "")

      ## How many lines the text has.
      def size = lines.size

      ## The offset in the text of the mark at +line+ and +column+. A mark past the last line, where
      ## libyaml puts a value the text leaves out, is at the text's end.
      def offset(line, column) = [starts.fetch(line, text.length) + column, text.length].min

      ## The line break the text uses: its first CR LF, CR or LF, or LF when it has none.
      def newline = text[/\r\n?|\n/] || "\n"

      ## Whether the text's last line ends with a line break.
      def ends_with_break? = text.match?(FINAL_BREAK)

      private

      attr_reader :text

      def lines = @lines ||= text.scan(LINE)

      def starts = @starts ||= lines.each_with_object([0]) { |line, starts| starts << (starts.last + line.length) }
    end
  end
end
