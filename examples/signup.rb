# frozen_string_literal: true

require_relative "../lib/kudamono"

Signup = Kudamono.app do
  title "Sign up"
  state name: "", password: "", message: ""

  on(change: %i[name password]) { state.message = "" }
  on(:esc) { quit }

  def missing = "Name and password are required"

  def submit
    blank = [state.name, state.password].any? { |value| value.match?(/\A[[:space:]]*\z/) }
    name = state.name[/[^[:space:]](?:.*[^[:space:]])?/m]
    state.message = blank ? missing : "Welcome, #{name}!"
  end

  def clear
    state.name = state.password = state.message = ""
    focus :name
  end

  view do
    vertical title: "Sign up", border: :round, padding: 1, gap: 1 do
      grid columns: [:auto, :grow], column_gap: 2 do
        label "Name"
        input(:name, placeholder: "Ada") { focus :password }
        label "Password"
        input(:password, mask: true) { submit }
      end
      horizontal gap: 1 do
        button("Create account") { submit }
        button("Clear") { clear }
      end
      wrong = state.message == missing
      label wrong ? [[state.message, { underline: :curly, underline_colour: :red }]] : state.message
    end
    label "tab: next  enter: press  esc: quit", wrap: false, dim: true
  end
end

Signup.run if $PROGRAM_NAME == __FILE__
