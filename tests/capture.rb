module RBTest
  def self.shot(name)
    if Graphics.respond_to?(:screenshot)
      snap=Graphics.snap_to_bitmap
      (snap.hires || snap).to_file(name+".png")
      snap.dispose
    else
      title = "\0" * 256
      Win32API.new('kernel32','GetPrivateProfileStringA','pppplp','l').call("Game","Title","",title,255,".\\Game.ini")
      h = Win32API.new('user32','FindWindowA','pp','l').call('RGSS Player',title)
      return if h==0
      pid = [0].pack('L')
      Win32API.new('user32','GetWindowThreadProcessId','lp','l').call(h,pid)
      return if pid.unpack('L')[0]!=Win32API.new('kernel32','GetCurrentProcessId','','l').call
      Win32API.new('screenshot','Screenshot','llllpll','').call(0,0,640,480,name+".jpg",h,1)
    end
  end
end

