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

      ## Asks a question, like CommandKit's +ask+, but exits with an error once
      ## standard input is closed, since the question can never be answered.
      ##
      ##   $ gempilot create my_gem < /dev/null
      ##   # create: can't ask for Test framework: standard input is closed; pass it as an option (see --help)
      def ask(prompt, default: nil, required: false)
        question = default ? "#{prompt.chomp} [#{default}]" : prompt.chomp
        loop do
          stdout.print("#{question}: ")
          answer = stdin.gets(chomp: true) || exit_unanswered(prompt)
          return answer unless answer.empty?
          return default || answer unless required
        end
      end

      private

      def exit_unanswered(prompt)
        label = prompt.gsub(/\e\[[\d;]*m/, "")
        print_error("can't ask for #{label}: standard input is closed; pass it as an option (see --help)")
        exit 1
      end
    end
  end
end
