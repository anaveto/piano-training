# The usual way of each part

One line for each part that can be built in more than one way: how it is usually built, where that was read, and what this app does. A new part gets its line, looked up first, in the same commit. The check at the commit reads the first and the third column.

| Part | Usual way | Source | Here |
| --- | --- | --- | --- |
| Timed runs | the page around YouTube's player asks for its time again and again and tells it to the app, in YouTube's own helper every half second; an end given with the start (`endSeconds`) no longer holds after `seekTo` | [IFrame Player API](https://developers.google.com/youtube/iframe_api_reference), [youtube-ios-player-helper](https://github.com/youtube/youtube-ios-player-helper) | the same, 25 times a second, so that a passage ends at its bar |
