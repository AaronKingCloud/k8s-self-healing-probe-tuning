### Aaron King ####

from flask import Flask, jsonify
import os
import socket
import time
import signal
import sys

# Flask application instance
app = Flask(__name__)

# Global variable to track wedged state
wedged = False

# Read environment variables for configuration
startup_delay = int(
    os.getenv("STARTUP_DELAY_SECONDS", "0")
)

health_latency = int(
    os.getenv("HEALTHZ_LATENCY_MS", "0")
)

student_id = os.getenv(
    "STUDENT_ID",
    "STUDENT_ID"
)

# Exit cleanly when Kubernetes sends SIGTERM.
# The app runs as PID 1 in the container, and Linux ignores SIGTERM
# for PID 1 unless the program installs a handler. Without this,
# every kill waited the full 30 s grace period before SIGKILL.
def handle_sigterm(signum, frame):
    print("Received SIGTERM, shutting down", flush=True)
    sys.exit(0)


signal.signal(signal.SIGTERM, handle_sigterm)

# Get the hostname of the machine
hostname = socket.gethostname()

# Print startup message and delay application start
print(
    f"Starting application with "
    f"{startup_delay}s startup delay",
    flush=True
)

time.sleep(startup_delay)


# Define Flask routes
@app.route("/")
def home():
    hostname = socket.gethostname()

    return (
        f"hello from {student_id} "
        f"pod={hostname}\n"
    )


@app.route("/healthz")
def healthz():
    global wedged

    # Simulate health check latency
    time.sleep(
        health_latency / 1000
    )

    # Return 500 if wedged, otherwise return 200
    if wedged:
        return (
            f"wedged {student_id} pod={hostname}\n",
            500
        )

    # Return 200 OK if not wedged
    return (
        f"ok {student_id} pod={hostname}\n",
        200
    )


@app.route(
    "/wedge",
    methods=["GET", "POST"]
)
def wedge():
    global wedged

    wedged = True

    return jsonify(
        {
            "status": "wedged",
            "student_id": student_id,
            "hostname": hostname
        }
    )


if __name__ == "__main__":
    # Run the Flask application
    app.run(
        host="0.0.0.0",
        port=8080
    )