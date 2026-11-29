import os

/// `log stream --predicate 'subsystem == "app.vorleser"'` to watch what the app is doing.
let vlog = Logger(subsystem: "app.vorleser", category: "main")
