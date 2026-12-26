cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.1.2"
  sha256 arm:   "515c4baa34c9e00ce5d59774f32470a78a573d39f29178ab058a5da5365b216b",
         intel: "2b03de473eb0ad45913a784e029adeb65c1f15420c2e1de56987e97350dacd7b"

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
