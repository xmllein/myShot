cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.0.6"
  sha256 arm:   "1d4a95a7c396eb6495f3feb0c194db44c5d67fe49d598714f5ba1036e134fc71",
         intel: "3223a509c8be1d848a0907ccc95f3564c44c7c0a40497515ce15349d8b4e5c58"

  url "https://github.com/xmllein/myShot/releases/download/v#{version}/myShot-v#{version}-macos-#{arch}.dmg"
  name "myShot"
  desc "Fast, lightweight, local-first macOS screenshot, annotation, pin, OCR, and recording suite"
  homepage "https://github.com/xmllein/myShot"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :ventura"

  app "myShot.app"

  zap trash: [
    "~/Library/Application Support/io.myshot.myShot",
    "~/Library/Preferences/io.myshot.app.plist",
  ]
end
