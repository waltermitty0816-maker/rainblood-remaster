# tests/smoke.rb - 改键插件与基础环境自动化冒烟测试
class Scene_Intro
  alias original_main main

  def main
    log = nil
    begin
      raise 'Test only' unless File.read('.rainblood-build').include?('smoke')
      log = File.open('Playtest.log', 'w')
      log.sync = true
      assert = ->(ok, msg) { log.puts("#{ok ? 'PASS' : 'FAIL'}: #{msg}"); raise msg unless ok }

      original_main # 先调用原方法初始化数据

      # 字体与逻辑分辨率检查
      assert.call(Font.exist?(RB.font) == true, "Font.exist?(RB.font=#{RB.font.inspect})")
      assert.call(Graphics.width == 640 && Graphics.height == 480,
                  "Graphics #{Graphics.width}x#{Graphics.height} == 640x480")

      log.puts "Display #{Graphics.display_width}x#{Graphics.display_height}, zoom #{Graphics.scale}"
      # 输出鼠标与常用 Input 键常量
      cs = %i[MOUSELEFT MOUSEMIDDLE MOUSERIGHT UP DOWN LEFT RIGHT A B C L R]
      vals = cs.map { |c| "#{c}=#{Input.const_defined?(c) ? Input.const_get(c).inspect : :undef}" }
      log.puts("Input consts: #{vals.join(' ')}")

      # Monkeypatch Input.raw_key_states 返回可控的 512 长度 SDL 键位数组
      $smoke_keys = Array.new(512, false)
      def Input.raw_key_states; $smoke_keys.dup; end

      step = ->(*codes) do
        $smoke_keys.fill(false)
        codes.each { |c| $smoke_keys[c] = true }
        Input.update
      end

      step.call; step.call # 复位前帧状态

      # 依次测试 W(26)/S(22)/A(4)/D(7) 按下、长按、松开及 W 不触发 Input::R
      [['W', 26, Input::UP, 8], ['S', 22, Input::DOWN, 2],
       ['A', 4, Input::LEFT, 4], ['D', 7, Input::RIGHT, 6]].each do |k, code, btn, dir|
        step.call(code)
        assert.call(Input.trigger?(btn) && Input.press?(btn) && Input.dir4 == dir, "#{k} press")
        assert.call(!Input.trigger?(Input::R) && !Input.press?(Input::R), 'W no Input::R') if k == 'W'
        step.call(code)
        assert.call(!Input.trigger?(btn) && Input.press?(btn) && Input.dir4 == dir, "#{k} hold")
        step.call
        assert.call(!Input.press?(btn) && !Input.trigger?(btn) && Input.dir4 == 0, "#{k} release")
      end

      # 测试 E(8) 映射为 Input::C
      step.call(8)
      assert.call(Input.trigger?(Input::C) && Input.press?(Input::C), 'E->C press')
      step.call(8)
      assert.call(!Input.trigger?(Input::C) && Input.press?(Input::C), 'E->C hold')
      step.call
      assert.call(!Input.press?(Input::C) && !Input.trigger?(Input::C), 'E->C release')

      File.write('Done.txt', 'PASS')
      log.puts('DONE: PASS')
    rescue SystemExit
      raise
    rescue Exception => e
      log.puts("ERR: #{e.class}: #{e.message}") if log && !log.closed?
      File.write('Fail.txt', "#{e.class}: #{e.message}\n#{(e.backtrace || []).join("\n")}\n")
    ensure
      log.close if log && !log.closed?
    end
    exit
  end
end

