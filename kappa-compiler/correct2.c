#include "kappalib.h"


typedef struct RandomNumberGenerator {
    int number;
    int (*next)(struct RandomNumberGenerator *self);
} RandomNumberGenerator;

int next(struct RandomNumberGenerator *self) {
    self->number = ((int)((self->number * 75 + 74)) % (int)(65537));
    if (self->number < 0) {
        self->number = -self->number;
    }
    return self->number;
}

RandomNumberGenerator ctor_RandomNumberGenerator = { .next = next };

void swap(int *a, int i, int j);
void quickSort(int *a, int low, int high);
void printArray(int *a, int size);

void swap(int *a, int i, int j) {
    int temp;
    temp = a[i];
    a[i] = a[j];
    a[j] = temp;
}

void quickSort(int *a, int low, int high) {
    int pivot, i, j;
    if (low < high) {
        pivot = low;
        i = low;
        j = high;
        while (i < j) {
            while (a[i] <= a[pivot] && i < high) {
                i = i + 1;
            }
            while (a[j] > a[pivot]) {
                j = j - 1;
            }
            if (i < j) {
                swap(a, i, j);
            }
        }
        swap(a, pivot, j);
        quickSort(a, low, j - 1);
        quickSort(a, j + 1, high);
    }
}

void printArray(int *a, int size) {
    for (int i = 0; i < size; i++) {
        writeInteger(a[i]);
        if (i == size - 1) {
            continue;
        }
        writeStr(", ");
    }
    writeStr("\n");
}

int main() {
    const int aSize = 100;
    int a[100];
    RandomNumberGenerator rand = ctor_RandomNumberGenerator;
    writeStr("Give a seed for the random number generator: ");
    rand.number = ((int)(readInteger()) % (int)(65537));
    for (int i = 0; i < aSize; i++) {
        a[i] = ((int)(rand.next(&rand)) % (int)(1000));
    }
    writeStr("Random array generated: ");
    printArray(a, aSize);
    quickSort(a, 0, aSize - 1);
    writeStr("Sorted array: ");
    printArray(a, aSize);
}

/* Your program is syntactically correct! */
