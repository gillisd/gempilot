require "yaml"

module Gempilot
  class RBSCollection
    ## The text of an +rbs_collection.yaml+ and the settings rbs reads from it. It raises Invalid,
    ## naming the file, when rbs can't use the text as settings or a rewrite would lose content
    ## from it; YAML that does not parse raises Psych::SyntaxError, which names the file too.
    ##
    ##   text = Gempilot::RBSCollection::SettingsText.new("gems: # stdlib\n  - name: erb\n",
    ##                                                    filename: "rbs_collection.yaml")
    ##   text.gems                                   # => [{"name" => "erb"}]
    ##   text.with_gems([{ "name" => "json" }]).to_s # => "gems: # stdlib\n  - name: json\n"
    class SettingsText
      EMPTY = "the file is empty: restore it, or delete it so rbs collection init writes a fresh one".freeze
      NOT_A_MAP = "the file must be a map of settings".freeze
      MANY_DOCUMENTS = "the file must hold one YAML document".freeze
      REPEATED_KEYS = "each setting must appear once".freeze
      NOT_A_LIST = '"gems" must be a list of entries like "- name: json"'.freeze
      ENTRY_NOT_A_MAP = 'each "gems" entry must be a map like "name: json"'.freeze
      UNLOADABLE = "the file holds YAML that rbs does not load".freeze
      ORDERED_MAP = "the file must not use ordered maps (!!omap), which Psych loads keeping one key and value per " \
                    "entry: write a plain map instead".freeze
      BYTE_ORDER_MARK = "the file starts with a byte order mark, which makes rbs read only part of it: remove the " \
                        "mark".freeze
      BOM = 0xFEFF.chr(Encoding::UTF_8).freeze
      private_constant :EMPTY, :NOT_A_MAP, :MANY_DOCUMENTS, :REPEATED_KEYS, :NOT_A_LIST, :ENTRY_NOT_A_MAP, :UNLOADABLE,
                       :ORDERED_MAP, :BYTE_ORDER_MARK, :BOM

      def initialize(text, filename:)
        @text = text
        @filename = filename
      end

      ## The entries of the +gems:+ list, as a frozen copy; empty when the text gives no list.
      def gems
        list = settings["gems"] || []
        refuse(NOT_A_LIST, list) unless list.is_a?(Array)
        list.each { refuse(ENTRY_NOT_A_MAP, it) unless it.is_a?(Hash) }
        Ractor.make_shareable(list, copy: true)
      end

      ## The text with +list+ as its +gems:+ list, edited in place as GemsEdit does; when the edited
      ## text would not read back as exactly the new settings, the text #rewritten_with_gems gives.
      def with_gems(list)
        edited = self.class.new(edit_gems(list), filename:)
        edited.reads_as?(settings.merge("gems" => list)) ? edited : rewritten_with_gems(list)
      end

      ## The settings with +list+ as their +gems:+ list, written out whole with YAML.dump, without
      ## the text's comments.
      def rewritten_with_gems(list) = self.class.new(YAML.dump(settings.merge("gems" => list)), filename:)

      ## The text.
      def to_s = text

      protected

      def reads_as?(wanted)
        begin
          settings == wanted
        rescue Invalid, Psych::SyntaxError
          false
        end
      end

      private

      attr_reader :text, :filename

      def edit_gems(list) = GemsEdit.new(text, outline, from: gems, to: list).to_s

      def refuse(problem, value)
        raise Invalid, "#{filename}: #{problem}, got #{value.inspect}"
      end

      def settings
        @settings ||= read_settings
      end

      # rbs reads only the first document and the last of a repeated key; a rewrite would lose the
      # rest. Documents are counted before loading, since loading reads only the first.
      def read_settings
        refuse(MANY_DOCUMENTS, outline.document_count) if outline.document_count > 1
        loaded_map.tap { refuse_lossy_shapes }
      end

      # Ordered maps first: the repeated-key check reads maps the way Psych revives plain ones.
      def refuse_lossy_shapes
        tags = outline.ordered_map_tags
        refuse(ORDERED_MAP, tags) unless tags.empty?
        repeated = outline.repeated_keys
        refuse(REPEATED_KEYS, repeated) unless repeated.empty?
      end

      def loaded_map
        loaded = load_yaml(text)
        refuse(EMPTY, loaded) unless loaded
        refuse(NOT_A_MAP, loaded) unless loaded.is_a?(Hash)
        loaded
      end

      # As rbs reads YAML: its YAML.load is Psych's safe_load permitting Symbol.
      def load_yaml(yaml)
        begin
          YAML.safe_load(yaml, permitted_classes: [Symbol], filename:)
        rescue Psych::SyntaxError
          raise
        rescue StandardError, SystemStackError => e
          refuse(UNLOADABLE, e.message)
        end
      end

      def outline = @outline ||= parse_outline

      # libyaml counts a byte order mark as a column, so keys on the first line sit one column past
      # the rest: the text does not parse, and rbs's YAML.load reads only up to where it stops.
      def parse_outline
        begin
          Outline.new(text, filename:) { load_yaml(it) }
        rescue Psych::SyntaxError
          refuse(BYTE_ORDER_MARK, BOM) if text.start_with?(BOM) && parses?(text.delete_prefix(BOM))
          raise
        end
      end

      def parses?(yaml)
        begin
          Psych.parse_stream(yaml)
          true
        rescue Psych::SyntaxError
          false
        end
      end
    end
  end
end
