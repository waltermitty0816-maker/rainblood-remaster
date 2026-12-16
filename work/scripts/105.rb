#==============================================================================
# ■ Main
#------------------------------------------------------------------------------
# 　各定义结束后、从这里开始实际处理。
#==============================================================================
#unless $keybd
#$keybd = Win32API.new 'user32.dll', 'keybd_event', ['i', 'i', 'l', 'l'], 'v'
 #$keybd.call 0xA4, 0, 0, 0
 #$keybd.call 13, 0, 0, 0
 #$keybd.call 13, 0, 2, 0
 #$keybd.call 0xA4, 0, 2, 0
#end
begin
  
  
# 准备过渡
  # 设置系统默认字体
  Font.default_name = (["楷体","黑体","宋体"])
  Graphics.freeze
  # 生成场景对像 (标题画面)

 $scene = Scene_Intro.new

  
  # $scene 为有效的情况下调用 main 过程
  while $scene != nil
    $scene.main
  end
  # 淡入淡出
  Graphics.transition(20)
rescue Errno::ENOENT
  # 补充 Errno::ENOENT 以外错误
  # 无法打开文件的情况下、显示信息后结束
  filename = $!.message.sub("No such file or directory - ", "")
  print("Can not find file #{filename}。 ")
end
