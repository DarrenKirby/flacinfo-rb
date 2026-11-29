# frozen_string_literal: true

class FlacInfo
  # FlacInfoError is raised for general user errors.
  # It will print a string that describes the problem.
  class Error < StandardError; end

  # FlacInfoReadError is raised when an error occurs parsing the Flac file.
  # It will print a string that describes in which block the error occurred.
  class ReadError < Error; end

  # FlacInfoWriteError is raised when an error occurs writing the Flac file.
  # It will print a string that describes where the error occurred.
  class WriteError < Error; end
end
