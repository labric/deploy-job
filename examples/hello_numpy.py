# /// script
# dependencies = ["numpy"]
# ///

import numpy as np

print("Hello from Labric!")

measurements = np.array([12.5, 15.0, 17.5, 20.0, 22.5])

print(f"Count: {measurements.size}")
print(f"Mean: {np.mean(measurements):.1f}")
print(f"Min: {np.min(measurements):.1f}")
print(f"Max: {np.max(measurements):.1f}")
