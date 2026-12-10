cask "signalladder" do
  version "1.3.0"
  sha256 "5c6b4a0b1faf26831ae68e0c39e81c647a9408097663964a996ae86de8e6e091"

  url "https://github.com/JWhite212/SignalLadder/releases/download/v#{version}/SignalLadder-#{version}.dmg"
  name "SignalLadder"
  desc "Sounds or speaks only for the notifications your rules pick out"
  homepage "https://github.com/JWhite212/SignalLadder"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "SignalLadder.app"

  uninstall quit: "com.jamiewhite.signalladder"

  zap trash: [
    "~/Library/Application Support/com.jamiewhite.signalladder",
    "~/Library/Preferences/com.jamiewhite.signalladder.plist",
  ]
end
