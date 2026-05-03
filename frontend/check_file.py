
import os

def check_file(filename):
    with open(filename, 'rb') as f:
        content = f.read()
    
    try:
        text = content.decode('utf-8')
        print("UTF-8 Decode: OK")
    except UnicodeDecodeError as e:
        print(f"UTF-8 Decode: FAILED at {e.start}")
        return

    # Check for non-ASCII
    for i, char in enumerate(text):
        if ord(char) > 127:
            print(f"Non-ASCII character '{char}' (U+{ord(char):04X}) at line {text.count('\\n', 0, i) + 1}")

check_file('c:\\Users\\USER\\celebrity_housing\\frontend\\lib\\booking_request_pending_page.dart')
