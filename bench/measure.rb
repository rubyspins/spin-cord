def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

def measure
  count = ARGV.fetch(1).to_i
  20.times { yield }
  times = []
  start = now
  count.times do
    before = now
    raise "bad response" unless yield["id"] == "1"

    times << now - before
  end
  elapsed = now - start
  puts "#{count / elapsed} #{times.sort[(count * 0.95).ceil - 1] * 1000}"
end
