from fastapi import FastAPI
from fastapi.responses import PlainTextResponse


app = FastAPI(
    title="Hello word api",
    description="Easy api for monitoring",
    version="1.0.0",
)

@app.get('/',response_class=PlainTextResponse)
def hello():
    return "Hello word!"

# endpoint для проверки работоспособности приложения 
@app.get('/health', response_class=PlainTextResponse)
def health_check():
    return "OK"