# frozen_string_literal: true
# Handles RBS method definitions (def name: signature).
#
# Creates a {YARD::CodeObjects::MethodObject} for each declaration
# and infers @param, @return, @yield, and @yieldparam tags from the
# RBS type signature when those tags are absent from the docstring.
class YARD::Handlers::RBS::MethodHandler < YARD::Handlers::RBS::Base
  include YARD::Handlers::RBS::SignatureTagMethods

  handles :method_def

  process do
    obj = register MethodObject.new(namespace, statement.name, statement.scope || :instance)
    obj.visibility = statement.visibility if statement.visibility
    apply_signature_tags(obj, statement.name, statement.signatures)
    # Copy the tags to the private instance method of a `self?.` method too.
    register_module_function(obj)

    # For initialize, ensure the return type is the class, not void.
    if statement.name == 'initialize'
      ret_tags = obj.tags(:return)
      if ret_tags.none? || (ret_tags.length == 1 && ret_tags.first.types == ['void'])
        obj.docstring.delete_tags(:return)
        obj.add_tag YARD::Tags::Tag.new(:return, "a new instance of #{namespace.name}",
                                        [namespace.name.to_s])
      end
    end
  end

  # Convert an RBS type string to an array of YARD type strings.
  #
  # @param rbs [String] e.g. "String | Integer", "Array[String]", "bool"
  # @return [Array<String>]
  def self.rbs_type_to_yard_types(rbs)
    rbs = rbs.strip
    return ['void']    if rbs == 'void'
    return ['Boolean'] if rbs == 'bool'
    return ['Object']  if rbs == 'untyped'
    return ['nil']     if rbs == 'nil'

    # Strip outer parentheses: `(String | Integer)` → recurse on inner.
    if rbs.start_with?('(') && rbs.end_with?(')') && bracket_depth(rbs[1..-2]) == 0
      return rbs_type_to_yard_types(rbs[1..-2])
    end

    # `Type?` is shorthand for `Type | nil` when the ? is outermost.
    if rbs =~ /\A(.+)\?\z/ && bracket_depth($1) == 0
      return rbs_type_to_yard_types($1) + ['nil']
    end

    split_on_pipe(rbs).map { |t| t.strip }
  end

  private

  # Split +str+ on `|` that are not inside brackets.
  def self.split_on_pipe(str)
    depth = 0
    parts = []
    cur   = String.new('')
    str.each_char do |c|
      case c
      when '(', '[', '{'
        depth += 1
        cur << c
      when ')', ']', '}'
        depth -= 1
        cur << c
      when '|'
        if depth == 0
          parts << cur.strip
          cur = String.new('')
        else
          cur << c
        end
      else
        cur << c
      end
    end
    parts << cur.strip unless cur.strip.empty?
    parts
  end

  # Return the bracket depth of the full string (should be 0 for well-formed types).
  def self.bracket_depth(str)
    depth = 0
    str.each_char do |c|
      case c
      when '(', '[', '{' then depth += 1
      when ')', ']', '}' then depth -= 1
      end
    end
    depth
  end
end
