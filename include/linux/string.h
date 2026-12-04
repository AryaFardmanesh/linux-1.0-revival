#ifndef _LINUX_STRING_H_
#define _LINUX_STRING_H_

#include <linux/types.h>	/* for size_t */

#ifndef NULL
#define NULL ((void *)0)
#endif

/*
 * String and memory routines for the Linux 1.0 revival.
 *
 * The original implementation used GCC inline assembly written for
 * early GCC versions. Modern GCC rejects several of those constructs
 * because input operands were also listed as clobbered registers.
 *
 * These implementations preserve the historical interfaces and
 * semantics while allowing modern GCC to perform register allocation
 * and optimization safely.
 *
 * Copyright (C) 1991, 1992 Linus Torvalds
 */

/*
 * Prefer GNU inline semantics that remain predictable with modern GCC.
 *
 * __always_inline__ is deliberately not used: forcing every routine
 * inline can increase kernel size considerably. At -O2, GCC can inline
 * these functions when profitable.
 */
#ifndef __STRING_INLINE
#define __STRING_INLINE extern __inline__ __attribute__((__gnu_inline__))
#endif

__STRING_INLINE char *strcpy(char *dest, const char *src)
{
	char *ret = dest;

	while ((*dest++ = *src++) != '\0')
		;

	return ret;
}

__STRING_INLINE char *strncpy(char *dest, const char *src, size_t count)
{
	char *ret = dest;

	while (count != 0) {
		char ch = *src;

		*dest++ = ch;
		--count;

		if (ch == '\0') {
			while (count != 0) {
				*dest++ = '\0';
				--count;
			}
			break;
		}

		++src;
	}

	return ret;
}

__STRING_INLINE char *strcat(char *dest, const char *src)
{
	char *ret = dest;

	while (*dest != '\0')
		++dest;

	while ((*dest++ = *src++) != '\0')
		;

	return ret;
}

__STRING_INLINE char *strncat(char *dest, const char *src, size_t count)
{
	char *ret = dest;

	while (*dest != '\0')
		++dest;

	while (count != 0 && *src != '\0') {
		*dest++ = *src++;
		--count;
	}

	*dest = '\0';

	return ret;
}

__STRING_INLINE int strcmp(const char *cs, const char *ct)
{
	const unsigned char *s1 = (const unsigned char *)cs;
	const unsigned char *s2 = (const unsigned char *)ct;

	while (*s1 == *s2) {
		if (*s1 == '\0')
			return 0;
		++s1;
		++s2;
	}

	/*
	 * Preserve the historical Linux implementation's normalized result:
	 * -1, 0, or 1 rather than the byte-value difference.
	 */
	return (*s1 < *s2) ? -1 : 1;
}

__STRING_INLINE int strncmp(const char *cs, const char *ct, size_t count)
{
	const unsigned char *s1 = (const unsigned char *)cs;
	const unsigned char *s2 = (const unsigned char *)ct;

	while (count != 0) {
		if (*s1 != *s2)
			return (*s1 < *s2) ? -1 : 1;

		if (*s1 == '\0')
			return 0;

		++s1;
		++s2;
		--count;
	}

	return 0;
}

__STRING_INLINE char *strchr(const char *s, char c)
{
	char ch = c;

	for (;;) {
		if (*s == ch)
			return (char *)s;

		if (*s == '\0')
			return NULL;

		++s;
	}
}

__STRING_INLINE char *strrchr(const char *s, char c)
{
	const char *last = NULL;
	char ch = c;

	do {
		if (*s == ch)
			last = s;
	} while (*s++ != '\0');

	return (char *)last;
}

__STRING_INLINE size_t strspn(const char *cs, const char *ct)
{
	const char *start = cs;

	while (*cs != '\0') {
		const char *accept = ct;

		while (*accept != '\0' && *accept != *cs)
			++accept;

		if (*accept == '\0')
			break;

		++cs;
	}

	return (size_t)(cs - start);
}

__STRING_INLINE size_t strcspn(const char *cs, const char *ct)
{
	const char *start = cs;

	while (*cs != '\0') {
		const char *reject = ct;

		while (*reject != '\0' && *reject != *cs)
			++reject;

		if (*reject != '\0')
			break;

		++cs;
	}

	return (size_t)(cs - start);
}

__STRING_INLINE char *strpbrk(const char *cs, const char *ct)
{
	while (*cs != '\0') {
		const char *accept = ct;

		while (*accept != '\0') {
			if (*accept == *cs)
				return (char *)cs;
			++accept;
		}

		++cs;
	}

	return NULL;
}

__STRING_INLINE char *strstr(const char *cs, const char *ct)
{
	const char *haystack;

	if (*ct == '\0')
		return (char *)cs;

	for (haystack = cs; *haystack != '\0'; ++haystack) {
		const char *h = haystack;
		const char *n = ct;

		while (*n != '\0' && *h == *n) {
			++h;
			++n;
		}

		if (*n == '\0')
			return (char *)haystack;
	}

	return NULL;
}

__STRING_INLINE size_t strlen(const char *s)
{
	const char *start = s;

	while (*s != '\0')
		++s;

	return (size_t)(s - start);
}

/*
 * Historical non-reentrant strtok state.
 *
 * Keep the symbol name unchanged because another translation unit may
 * provide its storage. Do not make it static here without first checking
 * the existing definition and symbol table.
 */
extern char *___strtok;

__STRING_INLINE char *strtok(char *s, const char *ct)
{
	char *token;

	if (s == NULL)
		s = ___strtok;

	if (s == NULL)
		return NULL;

	/*
	 * Skip leading delimiter characters.
	 *
	 * If ct is empty, no character is a delimiter, so the whole remaining
	 * string becomes one token.
	 */
	while (*s != '\0') {
		const char *delim = ct;

		while (*delim != '\0' && *delim != *s)
			++delim;

		if (*delim == '\0')
			break;

		++s;
	}

	if (*s == '\0') {
		___strtok = NULL;
		return NULL;
	}

	token = s;

	while (*s != '\0') {
		const char *delim = ct;

		while (*delim != '\0' && *delim != *s)
			++delim;

		if (*delim != '\0') {
			*s = '\0';
			___strtok = s + 1;
			return token;
		}

		++s;
	}

	___strtok = NULL;
	return token;
}

__STRING_INLINE void *memcpy(void *to, const void *from, size_t n)
{
	unsigned char *dest = (unsigned char *)to;
	const unsigned char *src = (const unsigned char *)from;
	void *ret = to;

	while (n != 0) {
		*dest++ = *src++;
		--n;
	}

	return ret;
}

__STRING_INLINE void *memmove(void *dest, const void *src, size_t n)
{
	unsigned char *d = (unsigned char *)dest;
	const unsigned char *s = (const unsigned char *)src;
	void *ret = dest;

	if (d == s || n == 0)
		return ret;

	/*
	 * Compare integer addresses instead of relationally comparing pointers
	 * to unrelated C objects. On this 32-bit kernel, unsigned long can hold
	 * any data pointer.
	 */
	if ((unsigned long)d < (unsigned long)s) {
		while (n != 0) {
			*d++ = *s++;
			--n;
		}
	} else {
		d += n;
		s += n;

		while (n != 0) {
			*--d = *--s;
			--n;
		}
	}

	return ret;
}

__STRING_INLINE int memcmp(const void *cs, const void *ct, size_t count)
{
	const unsigned char *s1 = (const unsigned char *)cs;
	const unsigned char *s2 = (const unsigned char *)ct;

	while (count != 0) {
		if (*s1 != *s2)
			return (*s1 < *s2) ? -1 : 1;

		++s1;
		++s2;
		--count;
	}

	return 0;
}

__STRING_INLINE void *memchr(const void *cs, char c, size_t count)
{
	const unsigned char *s = (const unsigned char *)cs;
	unsigned char ch = (unsigned char)c;

	while (count != 0) {
		if (*s == ch)
			return (void *)s;

		++s;
		--count;
	}

	return NULL;
}

__STRING_INLINE void *memset(void *s, char c, size_t count)
{
	unsigned char *dest = (unsigned char *)s;
	unsigned char ch = (unsigned char)c;
	void *ret = s;

	while (count != 0) {
		*dest++ = ch;
		--count;
	}

	return ret;
}

#undef __STRING_INLINE

#endif /* _LINUX_STRING_H_ */
