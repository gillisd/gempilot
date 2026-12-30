require "command_kit/command"
require "command_kit/colors"
require "command_kit/interactive"
require "command_kit/bug_report"

module Gempilot
  class CLI
    ## Base command class for all gempilot subcommands.
    class Command < CommandKit::Command
      include CommandKit::Colors
      include CommandKit::Interactive
      include CommandKit::BugReport

      bug_report_url "https://github.com/gillisd/gempilot/issues/new"

      ## Asks a question, like CommandKit's +ask+. Once standard input is closed it
      ## takes the default, or exits with an error if the question has none.
      ##
      ##   $ gempilot new < /dev/null
      ##   gempilot new: can't ask for Type (1, 2, 3): stdin is closed; pass it on the command line (see --help)
      def ask(prompt, default: nil, required: false)
        question = default ? "#{prompt.chomp} [#{default}]" : prompt.chomp
        loop do
          stdout.print("#{question}: ")
          answer = stdin.gets(chomp: true) || default || exit_unanswered(prompt)
          return answer unless answer.empty?
          return default || answer unless required
        end
      end

      private

      def exit_unanswered(prompt)
        label = prompt.gsub(/\e\[[\d;]*m/, "")
        print_error("can't ask for #{label}: stdin is closed; pass it on the command line (see --help)")
        exit 1
      end
    end
  end
end
