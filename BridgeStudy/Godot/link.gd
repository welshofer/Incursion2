extends RefCounted
## GodotMatchBridge v1. No simulation state or opponent control lives here.
signal frame_received(frame: Dictionary)
signal disconnected(reason: String)

var peer := StreamPeerTCP.new()
var joined := false
var generation := 0
var token := ""
var buffer := PackedByteArray()
var silence := 0.0
var closed := false

func start() -> void:
    var args := OS.get_cmdline_user_args()
    var p := args.find("--port")
    var t := args.find("--token")
    if p == -1 or t == -1 or p+1 >= args.size() or t+1 >= args.size():
        fail("Open The Crossing.app to start the Swift host.")
        return
    token = args[t+1]
    if peer.connect_to_host("127.0.0.1", int(args[p+1])) != OK:
        fail("The local host could not be reached.")

func send(message: Dictionary) -> void:
    if closed or peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
        return
    if peer.put_data((JSON.stringify(message)+"\n").to_utf8_buffer()) != OK:
        fail("The host stopped accepting controls.")

func poll(dt: float) -> void:
    if closed: return
    silence += dt
    if silence > 15.0:
        fail("The local host stopped responding.")
        return
    peer.poll()
    if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
        if joined or peer.get_status() == StreamPeerTCP.STATUS_ERROR:
            fail("The local host disconnected.")
        return
    if not joined:
        peer.set_no_delay(true)
        send({"type":"hello", "version":1, "token":token})
        joined = true
    var count := peer.get_available_bytes()
    if count == 0: return
    var packet := peer.get_data(count)
    if packet[0] != OK:
        fail("The renderer lost its frame stream.")
        return
    buffer.append_array(packet[1])
    if buffer.size() > 2000000:
        fail("Invalid host message.")
        return
    var split := buffer.find(10)
    while split >= 0:
        var frame = JSON.parse_string(buffer.slice(0,split).get_string_from_utf8())
        buffer = buffer.slice(split+1)
        if frame is Dictionary:
            silence = 0.0
            match frame.get("type"):
                "frame":
                    if frame.get("version",0) == 1:
                        frame_received.emit(frame)
                "ping": send({"type":"pong"})
                "hostStatus": generation = int(frame.get("inputGeneration",0))
                "activate":
                    if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
                        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
                    DisplayServer.window_move_to_foreground()
        split = buffer.find(10)

func fail(reason: String) -> void:
    if not closed:
        closed = true
        disconnected.emit(reason)
