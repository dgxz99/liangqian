package com.liangqian.server;

import lombok.extern.slf4j.Slf4j;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

/**
 * 两钱（LIANGQIAN）云端后端服务启动类
 */
@Slf4j
@SpringBootApplication
public class LiangqianServerApplication {

    /**
     * 服务启动入口
     *
     * @param args 命令行启动参数
     */
    public static void main(String[] args) {
        var context = SpringApplication.run(LiangqianServerApplication.class, args);
        var environment = context.getEnvironment();
        String activeProfiles = String.join(",", environment.getActiveProfiles());
        String port = environment.getProperty("server.port", "8080");
        log.info("两钱后端服务启动成功，activeProfiles={}，port={}", activeProfiles, port);
    }
}
