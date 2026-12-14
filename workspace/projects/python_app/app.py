import os
import sys

def fibonacci(n: int):
    a, b = 0, 1
    out = []
    for _ in range(n):
        out.append(a)
        a, b = b, a + b
    return out

if __name__ == "__main__":
    print(f"Python app ({sys.version.split()[0]}) in {os.getcwd()}: fib(8)={fibonacci(8)}")
