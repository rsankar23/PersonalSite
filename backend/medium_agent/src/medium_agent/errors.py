class ApiError(Exception):
    """Raised for caller-visible failures; mapped to an HTTP status by the API handler."""

    def __init__(self, status: int, message: str):
        super().__init__(message)
        self.status = status
        self.message = message
