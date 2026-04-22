.intel_syntax noprefix
.global _start

.section .data
response_header:
    .ascii "HTTP/1.0 200 OK\r\n\r\n"

response_header_len = . - response_header

response_404:
    .ascii "HTTP/1.0 404 Not Found\r\n\r\n"
response_404_len = . - response_404

response_201:
    .ascii "HTTP/1.0 201 Created\r\n\r\n"
response_201_len = . - response_201

bind_err:
    .ascii "bind() failed - try sudo or check port in use\n"
bind_err_len = . - bind_err

.section .bss
.lcomm reqbuf,  8192
.lcomm filebuf, 8192

.section .text

_start:
    #--------------------------------------------#
    # socket(AF_INET, SOCK_STREAM, 0)            #
    # rax = syscall number (41 for socket)       #
    # rdi = domain (2 = AF_INET)                 #
    # rsi = type   (1 = SOCK_STREAM / TCP)       #
    # rdx = protocol (0 = default)               #
    #--------------------------------------------#

    mov rax, 41             # syscall: socket
    mov rdi, 2              # AF_INET
    mov rsi, 1              # SOCK_STREAM
    mov rdx, 0              # protocol 0 = IP
    syscall                 # rax now has server socket fd
    mov r12, rax            # store server fd in r12 for overwrite rax later

    #------------------------------------------------------------#
    # prepare sockaddr_in on stack and bind to 0.0.0.0:8080      #
    #------------------------------------------------------------#

    sub rsp, 16                     # allocate space for sockaddr_in (16 bytes)
    mov WORD PTR [rsp],   2         # AF_INET
    mov WORD PTR [rsp+2], 0x901F    # the port 8080 in big-endian u can change this to bind to a different port (e.g. 80 = 0x0050)
    mov DWORD PTR [rsp+4], 0        # INADDR_ANY
    mov QWORD PTR [rsp+8], 0        # zero padding
    mov rax, 49                     # syscall: bind
    mov rdi, r12                    # store server fd in rdi
    mov rsi, rsp                    # pointer to sockaddr_in
    mov rdx, 16                     # size of sockaddr_in
    syscall                         # rax = 0 on success, -1 on failure

    # bind() failed if rax < 0
    cmp rax, 0
    jl bind_fail

    #------------------------------------------------------------#
    # listen(server_fd, backlog=10)                              #
    #------------------------------------------------------------#
    
    mov rax, 50                     # syscall: listen
    mov rdi, r12                    # server fd
    mov rsi, 10                     # backlog (10 pending connections allowed)
    syscall                         # rax = 0 on success, -1 on failure

parent_loop:

    #------------------------------------------------------------#
    # accept(server_fd, NULL, NULL)                              #
    #------------------------------------------------------------#
    
    mov rax, 43                     # syscall: accept
    mov rdi, r12                    # server fd
    mov rsi, 0                      # NULL for client address ptr (we don't care about client IP)
    mov rdx, 0                      # NULL for client address length ptr (we don't care about client IP)
    syscall                         # rax = client socket fd on success, -1 on failure
    mov r13, rax                    # r13 = client socket fd

    #-------------------------------------------------------------#
    # fork() -> child handles request, parent keeps accepting     #
    #-------------------------------------------------------------#
    
    mov rax, 57                     # syscall: fork
    syscall                         # rax = 0 in child, rax = child's PID in parent, -1 on failure
    cmp rax, 0                      # check if we're in the child process
    je child                        # if rax == 0, jump to child code

    # parent path: close client fd and continue loop 
    
    mov rax, 3                      # syscall: close
    mov rdi, r13                    # client fd
    syscall                         # close the client socket in the parent process
    jmp parent_loop                 # loop back to accept the next connection

child:
    # child path: close server fd (unused in child)

    mov rax, 3                      # syscall: close
    mov rdi, r12                    # server fd
    syscall                         # close the server socket in the child process

    #--------------------------------------------#
    # read(client_fd, reqbuf, 8191)              #
    #--------------------------------------------#
    
    mov rax, 0                      # syscall: read
    mov rdi, r13                    # client fd
    lea rsi, [rip+reqbuf]           # pointer to request buffer
    mov rdx, 8191                   # leave room for null terminator
    syscall                         # rax = number of bytes read, -1 on failure
    mov r9, rax                     # r9 = request size

    # add null terminator to safely parse as string
    
    lea rbx, [rip+reqbuf]           # rbx = pointer to request buffer
    mov BYTE PTR [rbx + r9], 0      # null-terminate the request string

    # dispatch by first request char: 'G' or 'P'

    movzx eax, BYTE PTR [rbx]       # load first byte of request (e.g. 'G' for GET, 'P' for POST)
    cmp al, 'G'                     # compare to 'G'
    je handle_get                   # if 'G', jump to GET handler
    cmp al, 'P'                     # compare to 'P'         
    je handle_post                  # if 'P', jump to POST handler                  
    jmp exit_child                  # if not GET or POST, just exit                     


#--------------------------------------------#
# GET handler                                #
#--------------------------------------------#

handle_get:
    # path begins after "GET "

    lea rsi, [rip+reqbuf+4]         # rsi = pointer to path in request (after "GET ")            

    # skip leading '/' so file opens relative to cwd

    cmp BYTE PTR [rsi], '/'         # if path starts with '/', skip it
    jne get_scan                    # if not '/', jump to get_scan to start scanning path
    inc rsi                         # skip leading '/' in path 

get_scan:
    mov rdi, rsi                    # rdi = pointer for scanning path string

get_loop:
    movzx eax, BYTE PTR [rdi]       # load current byte of path
    cmp al, ' '                     # check for space (end of path)
    je get_end                      # if space, jump to get_end to null-terminate path
    cmp al, 0                       # check for null terminator (end of string)
    je get_end                      # if null terminator, jump to get_end (malformed request but we can still try to open file)
    inc rdi                         # move to next byte                  
    jmp get_loop                    # keep scanning until the path ends

get_end:

    mov BYTE PTR [rdi], 0           # null-terminate path

    #--------------------------------------------#
    # open(path, O_RDONLY, 0)                    #   
    #--------------------------------------------#
    
    mov rax, 2                      # syscall: open
    mov rdi, rsi                    # rdi = pointer to path string
    xor rsi, rsi                    # rsi = flags = O_RDONLY (0)
    xor rdx, rdx                    # rdx = mode (not used for O_RDONLY)
    syscall                         # rax = file fd on success, -1 on failure
    mov r14, rax                    # r14 = opened file fd

    # if open failed -> return 404

    cmp r14, 0
    jl send_404

    #--------------------------------------------#
    # read(file_fd, filebuf, 8192)               #
    #--------------------------------------------#

    mov rax, 0                      # syscall: read                   
    mov rdi, r14                    # rdi = file fd 
    lea rsi, [rip+filebuf]          # rsi = pointer to file buffer
    mov rdx, 8192                   # rdx = number of bytes to read 
    syscall                         # rax = number of bytes read, -1 on failure
    mov r10, rax                    # r10 = file size read

    # close(file_fd)

    mov rax, 3                      # syscall: close
    mov rdi, r14                    # rdi = file fd
    syscall                         # close the file after reading

    # send HTTP 200 header
    mov rax, 1                      # syscall: write
    mov rdi, r13                    # rdi = client fd
    lea rsi, [rip+response_header]  # rsi = pointer to HTTP 200 OK header
    mov rdx, response_header_len    # rdx = header length
    syscall                         # send the HTTP 200 OK header to the client

    # send response body (file content)
    mov rax, 1                      # syscall: write
    mov rdi, r13                    # rdi = client fd
    lea rsi, [rip+filebuf]          # rsi = pointer to file buffer
    mov rdx, r10                    # rdx = number of bytes to write
    syscall                         # send the file content to the client
    jmp exit_child                  # after sending response, exit child process

send_404:
    # send HTTP 404 header
    mov rax, 1                      # syscall: write              
    mov rdi, r13                    # rdi = client fd
    lea rsi, [rip+response_404]     # rsi = pointer to HTTP 404 Not Found header
    mov rdx, response_404_len       # rdx = header length
    syscall                         # send the HTTP 404 Not Found header to the client
    jmp exit_child                  # after sending response, exit child process

#--------------------------------------------#
# POST handler                               #
#--------------------------------------------#

handle_post:
    # path begins after "POST "
    lea rsi, [rip+reqbuf+5]         # rsi = pointer to path in request (after "POST ")
    # skip leading '/'
    cmp BYTE PTR [rsi], '/'         # if path starts with '/', skip it
    jne post_scan                   # if not '/', jump to post_scan to start scanning path
    inc rsi                         # skip leading '/' in path

post_scan:
    mov rdi, rsi                    # rdi = pointer for scanning path string
post_loop:
    movzx eax, BYTE PTR [rdi]       # load current byte of path
    cmp al, ' '                     # check for space (end of path)
    je post_end                     # if space, jump to post_end to null-terminate path 
    cmp al, 0                       # check for null terminator (end of string)
    je post_end                     # if null terminator, jump to post_end (malformed request but we can still try to open file)
    inc rdi                         # move to next byte
    jmp post_loop                   # continue scanning path
post_end:
    mov BYTE PTR [rdi], 0           # null-terminate path
    mov r15, rsi                    # r15 = target path pointer

    #--------------------------------------------#
    # find CRLFCRLF (\r\n\r\n) to locate body    #
    #--------------------------------------------#

    lea rdi, [rip+reqbuf]           # rdi = pointer for scanning request buffer
find_body:
    # stop if scan runs past received bytes
    lea rcx, [rip+reqbuf]           # rcx = start of request buffer
    mov rax, rdi                    # rax = current scan pointer
    sub rax, rcx                    # rax = offset of current scan pointer in request buffer
    cmp rax, r9                     # compare offset to total bytes read
    jge exit_child                  # no body found, bail

    mov eax, DWORD PTR [rdi]        # load 4 bytes at current scan pointer
    cmp eax, 0x0a0d0a0d             # \r\n\r\n
    je body_found                   # if match, jump to body_found
    inc rdi                         # move to next byte and continue scanning
    jmp find_body                   # loop to find body start

body_found:
    add rdi, 4                      # rdi now points to start of body
    mov r8, rdi                     # r8 = pointer to body start

    # body_len = total_bytes_read - body_offset
    lea rcx, [rip+reqbuf]           # rcx = start of request buffer
    mov r10, r8                     # r10 = body start pointer
    sub r10, rcx                    # offset of body in buffer
    mov rax, r9                     # rax = total bytes read
    sub rax, r10                    # rax = body length
    mov r10, rax                    # r10 = body length

    #--------------------------------------------#
    # open(path, O_WRONLY|O_CREAT|O_TRUNC, 0644) #
    # flags value: 577                           #
    #--------------------------------------------#

    mov rax, 2                      # syscall: open
    mov rdi, r15                    # path
    mov rsi, 577                    # flags = O_WRONLY|O_CREAT|O_TRUNC
    mov rdx, 0644                   # mode = 0644 for created file
    syscall                         # rax = file fd on success, -1 on failure
    mov r14, rax                    # r14 = opened file fd

    cmp r14, 0                      # if open failed, return 404 (e.g. invalid path)
    jl send_404                     # if open failed, jump to send_404

    # write(file_fd, body_ptr, body_len)
    mov rax, 1                      # syscall: write
    mov rdi, r14                    # rdi = file fd
    mov rsi, r8                     # rsi = pointer to body start    
    mov rdx, r10                    # rdx = body length
    syscall                         # write body to file

    # close(file_fd)
    mov rax, 3                      # syscall: close
    mov rdi, r14                    # rdi = file fd 
    syscall                         # close the file after writing

    # send HTTP 201 Created header
    mov rax, 1                      # syscall: write
    mov rdi, r13                    # rdi = client fd
    lea rsi, [rip+response_201]     # rsi = pointer to HTTP 201 Created header
    mov rdx, response_201_len       # rdx = header length    
    syscall                         # send the HTTP 201 Created header to the client
    jmp exit_child                  # after sending response, exit child process  

#--------------------------------------------#
# error and exit paths                       #
#--------------------------------------------#

bind_fail:
    # write error to stderr and exit(1)
    mov rax, 1                      # syscall: write
    mov rdi, 2                      # rdi = 2 for stderr
    lea rsi, [rip+bind_err]         # rsi = pointer to bind error message
    mov rdx, bind_err_len           # rdx = length of bind error message
    syscall                         # write error message to stderr
    mov rax, 60                     # syscall: exit
    mov rdi, 1                      # rdi = 1 for exit status
    syscall                         # if bind fails, we exit the entire program since we can't serve any requests

exit_child:
    # close client fd and exit(0)
    mov rax, 3                      # syscall: close
    mov rdi, r13                    # rdi = client fd
    syscall                         # close the client file descriptor
    mov rax, 60                     # syscall: exit
    xor rdi, rdi                    # rdi = 0 for successful exit
    syscall                         # exit the child process    

